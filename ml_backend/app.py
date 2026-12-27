"""Flask API serving Privacy Guard ML predictions, 7-model metrics, and SHAP LinearExplainer."""

from __future__ import annotations

import json
import os
from pathlib import Path
from typing import Any

import joblib
import numpy as np
import pandas as pd
import shap
from flask import Flask, jsonify, request
from flask_cors import CORS

BASE_DIR = Path(__file__).resolve().parent
MODELS_DIR = BASE_DIR / "models"
METRICS_PATH = MODELS_DIR / "metrics.json"
BEST_PIPELINE_PATH = MODELS_DIR / "best_pipeline.joblib"
ALL_PIPELINES_PATH = MODELS_DIR / "all_pipelines.joblib"
SHAP_BG_PATH = MODELS_DIR / "shap_background.joblib"
SHAP_KMEANS_BG_PATH = MODELS_DIR / "shap_kmeans_background.joblib"


def _extract_instance_shap(raw_shap: Any, expected_value: Any) -> tuple[np.ndarray, float]:
    if isinstance(raw_shap, list):
        arr = np.asarray(raw_shap[1] if len(raw_shap) > 1 else raw_shap[0])
    else:
        arr = np.asarray(raw_shap)
        if arr.ndim == 3:
            arr = arr[:, :, 1 if arr.shape[2] > 1 else 0]
    instance = arr[0] if arr.ndim == 2 else arr.ravel()

    if isinstance(expected_value, (list, tuple, np.ndarray)):
        ev_arr = np.asarray(expected_value).ravel()
        base_val = float(ev_arr[1] if len(ev_arr) > 1 else ev_arr[0])
    else:
        base_val = float(expected_value)
    return instance, base_val


def create_app() -> Flask:
    app = Flask(__name__)
    CORS(app)

    def _load_artifacts() -> tuple[dict[str, Any], dict[str, Any], np.ndarray, np.ndarray]:
        if (
            not BEST_PIPELINE_PATH.exists()
            or not METRICS_PATH.exists()
            or not SHAP_BG_PATH.exists()
        ):
            raise FileNotFoundError(
                "Trained ML models are not available yet. "
                "Place the dataset in ml_backend/data/ and run train.py."
            )
        metrics = json.loads(METRICS_PATH.read_text(encoding="utf-8"))
        background = joblib.load(SHAP_BG_PATH)
        kmeans_bg = (
            joblib.load(SHAP_KMEANS_BG_PATH)
            if SHAP_KMEANS_BG_PATH.exists()
            else background[:20]
        )
        if ALL_PIPELINES_PATH.exists():
            pipelines = joblib.load(ALL_PIPELINES_PATH)
        else:
            pipelines = {
                metrics.get("primary_model", "Logistic Regression"): joblib.load(
                    BEST_PIPELINE_PATH
                )
            }
        return pipelines, metrics, background, kmeans_bg

    @app.get("/health")
    def health() -> tuple[Any, int]:
        models_ready = (
            BEST_PIPELINE_PATH.exists()
            and METRICS_PATH.exists()
            and SHAP_BG_PATH.exists()
        )
        return (
            jsonify(
                {
                    "status": "ok",
                    "models_ready": models_ready,
                }
            ),
            200,
        )

    @app.get("/metrics")
    def get_metrics() -> tuple[Any, int]:
        try:
            _, metrics, _, _ = _load_artifacts()
            return jsonify(metrics), 200
        except FileNotFoundError as exc:
            return jsonify({"error": str(exc)}), 503

    @app.post("/predict")
    def predict() -> tuple[Any, int]:
        try:
            pipelines, metrics, background, kmeans_bg = _load_artifacts()
        except FileNotFoundError as exc:
            return jsonify({"error": str(exc)}), 503

        payload = request.get_json(silent=True)
        if not isinstance(payload, dict):
            return jsonify({"error": "JSON object body is required."}), 400

        primary_model = metrics.get("primary_model", "Logistic Regression")
        selected_model = str(payload.get("model") or primary_model)
        if selected_model not in pipelines:
            return (
                jsonify(
                    {
                        "error": f"Unknown model '{selected_model}'.",
                        "available_models": list(pipelines.keys()),
                    }
                ),
                400,
            )

        feature_columns: list[str] = metrics["feature_columns"]
        missing = [col for col in feature_columns if col not in payload]
        if missing:
            return (
                jsonify(
                    {
                        "error": f"Missing required feature(s): {', '.join(missing)}",
                        "required_features": feature_columns,
                    }
                ),
                400,
            )

        pipeline = pipelines[selected_model]
        row_df = pd.DataFrame([{col: payload[col] for col in feature_columns}])
        probability = float(pipeline.predict_proba(row_df)[0, 1])
        threshold = (
            float(metrics.get("decision_threshold", 0.5))
            if selected_model == primary_model
            else 0.5
        )
        prediction = 1 if probability >= threshold else 0

        preprocessor = pipeline.named_steps["preprocessor"]
        classifier = pipeline.named_steps["classifier"]
        transformed = preprocessor.transform(row_df)
        feature_names = preprocessor.get_feature_names_out().tolist()

        if selected_model == "Logistic Regression":
            explainer_name = "LinearExplainer"
            explainer = shap.LinearExplainer(classifier, background)
            raw_shap = explainer.shap_values(transformed)
            instance_shap, base_val = _extract_instance_shap(
                raw_shap, explainer.expected_value
            )
        elif selected_model in {"Decision Tree", "Random Forest", "XGBoost", "LightGBM"}:
            explainer_name = "TreeExplainer"
            explainer = shap.TreeExplainer(classifier)
            raw_shap = explainer.shap_values(transformed)
            instance_shap, base_val = _extract_instance_shap(
                raw_shap, explainer.expected_value
            )
        else:
            explainer_name = "KernelExplainer"
            explainer = shap.KernelExplainer(
                lambda data: classifier.predict_proba(data)[:, 1],
                kmeans_bg,
            )
            raw_shap = explainer.shap_values(transformed, nsamples=80, silent=True)
            instance_shap, base_val = _extract_instance_shap(
                raw_shap, explainer.expected_value
            )

        contributions = sorted(
            [
                {"feature": fname, "shap_value": round(float(val), 5)}
                for fname, val in zip(feature_names, instance_shap)
            ],
            key=lambda item: abs(item["shap_value"]),
            reverse=True,
        )
        output_val = base_val + float(np.sum(instance_shap))

        return (
            jsonify(
                {
                    "model": selected_model,
                    "shap_explainer": explainer_name,
                    "decision_threshold": threshold,
                    "predicted_class": prediction,
                    "protection_probability": round(probability, 4),
                    "base_value": round(base_val, 5),
                    "output_value": round(output_val, 5),
                    "label": (
                        "Likely to Mask Identity"
                        if prediction == 1
                        else "Unlikely to Mask Identity"
                    ),
                    "shap_contributions": contributions,
                }
            ),
            200,
        )

    return app


app = create_app()

if __name__ == "__main__":
    port = int(os.environ.get("PORT", "5000"))
    app.run(host="0.0.0.0", port=port, debug=False)
