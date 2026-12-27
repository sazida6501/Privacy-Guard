"""API contract tests for the Privacy Guard Flask ML backend."""

from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from app import create_app


def test_health_endpoint() -> None:
    app = create_app()
    client = app.test_client()
    response = client.get("/health")
    assert response.status_code == 200
    body = response.get_json()
    assert body["status"] == "ok"
    assert body["models_ready"] is True


def test_metrics_endpoint_returns_all_models_and_baseline() -> None:
    app = create_app()
    client = app.test_client()
    response = client.get("/metrics")
    assert response.status_code == 200
    body = response.get_json()
    assert body["target_column"] == "Tried.Masking.Identity"
    assert body["primary_model"] == "Logistic Regression"
    assert body["shap_explainer"] == "LinearExplainer"
    assert len(body["models"]) == 7
    assert body["baseline"]["model"] == "Majority-Class Baseline"
    assert len(body["global_shap_importance"]) > 0
    assert len(body["models_shap"]) == 7
    for model_row in body["models"]:
        assert model_row["training_time_ms"] >= 0
        assert len(model_row["roc_curve"]) >= 2
        cm = model_row["confusion_matrix"]
        assert cm["tn"] + cm["fp"] + cm["fn"] + cm["tp"] == body["test_count"]
        model_shap = body["models_shap"][model_row["model"]]
        assert len(model_shap["global_importance"]) > 0
        assert len(model_shap["beeswarm"]) > 0


def test_predict_endpoint_returns_prediction_and_shap_for_all_7_models() -> None:
    app = create_app()
    client = app.test_client()
    expected_explainers = {
        "Logistic Regression": "LinearExplainer",
        "Decision Tree": "TreeExplainer",
        "Random Forest": "TreeExplainer",
        "XGBoost": "TreeExplainer",
        "LightGBM": "TreeExplainer",
        "K-Nearest Neighbors": "KernelExplainer",
        "Support Vector Machine": "KernelExplainer",
    }
    base_payload = {
        "Internet.Use": 1,
        "Smartphone": 1,
        "Sex": "Female",
        "Age": 28,
        "Region": "West",
        "Conservativeness": 3,
        "Info.On.Internet": 6,
        "Worry.About.Info": 1,
        "Privacy.Importance": 88.9,
        "Anonymity.Possible": 0,
        "Privacy.Laws.Effective": 0,
    }
    for model_name, explainer_name in expected_explainers.items():
        response = client.post(
            "/predict",
            json={**base_payload, "model": model_name},
        )
        assert response.status_code == 200
        body = response.get_json()
        assert body["model"] == model_name
        assert body["shap_explainer"] == explainer_name
        assert body["predicted_class"] in (0, 1)
        assert 0.0 <= body["protection_probability"] <= 1.0
        assert len(body["shap_contributions"]) > 0
        shap_sum = sum(c["shap_value"] for c in body["shap_contributions"])
        assert abs((body["base_value"] + shap_sum) - body["output_value"]) < 1e-2
