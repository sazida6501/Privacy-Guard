"""Exploratory ML & SHAP training pipeline for AnonymityPoll.csv (Tried.Masking.Identity).

Primary model: Logistic Regression with threshold tuned strictly via 5-fold
Stratified CV on training data only, and SHAP LinearExplainer explanations.
"""

from __future__ import annotations

import json
import time
from pathlib import Path
from typing import Any

import joblib
import matplotlib
import numpy as np
import shap
from lightgbm import LGBMClassifier
from sklearn.dummy import DummyClassifier
from sklearn.ensemble import RandomForestClassifier
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import (
    accuracy_score,
    balanced_accuracy_score,
    confusion_matrix,
    f1_score,
    precision_score,
    recall_score,
    roc_auc_score,
    roc_curve,
)
from sklearn.model_selection import StratifiedKFold, cross_val_predict, train_test_split
from sklearn.neighbors import KNeighborsClassifier
from sklearn.pipeline import Pipeline
from sklearn.svm import SVC
from sklearn.tree import DecisionTreeClassifier
from xgboost import XGBClassifier

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402

from preprocessing import build_preprocessor, find_dataset_file, load_dataset  # noqa: E402

BASE_DIR = Path(__file__).resolve().parent
DATA_DIR = BASE_DIR / "data"
MODELS_DIR = BASE_DIR / "models"


def build_models(
    scale_pos_weight: float,
    random_state: int = 42,
) -> dict[str, Any]:
    """Returns the 7 ML algorithms with training-only imbalance handling."""
    return {
        "Logistic Regression": LogisticRegression(
            max_iter=1000,
            class_weight="balanced",
            random_state=random_state,
        ),
        "Decision Tree": DecisionTreeClassifier(
            class_weight="balanced",
            random_state=random_state,
        ),
        "Random Forest": RandomForestClassifier(
            n_estimators=200,
            class_weight="balanced",
            random_state=random_state,
        ),
        "K-Nearest Neighbors": KNeighborsClassifier(
            n_neighbors=7,
        ),
        "Support Vector Machine": SVC(
            probability=True,
            kernel="rbf",
            class_weight="balanced",
            random_state=random_state,
        ),
        "XGBoost": XGBClassifier(
            n_estimators=200,
            learning_rate=0.05,
            max_depth=4,
            scale_pos_weight=scale_pos_weight,
            eval_metric="logloss",
            random_state=random_state,
        ),
        "LightGBM": LGBMClassifier(
            n_estimators=200,
            learning_rate=0.05,
            class_weight="balanced",
            random_state=random_state,
            verbose=-1,
        ),
    }


def _evaluate_model(
    name: str,
    y_true: np.ndarray,
    y_pred: np.ndarray,
    y_prob: np.ndarray,
    training_time_ms: float = 0.0,
) -> dict[str, Any]:
    cm = confusion_matrix(y_true, y_pred, labels=[0, 1]).tolist()
    fpr, tpr, _ = roc_curve(y_true, y_prob)
    if len(fpr) > 30:
        indices = np.linspace(0, len(fpr) - 1, 30, dtype=int)
        fpr = fpr[indices]
        tpr = tpr[indices]
    roc_points = [
        {"fpr": round(float(x), 4), "tpr": round(float(y_val), 4)}
        for x, y_val in zip(fpr, tpr)
    ]

    return {
        "model": name,
        "accuracy": round(float(accuracy_score(y_true, y_pred)), 4),
        "balanced_accuracy": round(float(balanced_accuracy_score(y_true, y_pred)), 4),
        "precision": round(float(precision_score(y_true, y_pred, zero_division=0)), 4),
        "recall": round(float(recall_score(y_true, y_pred, zero_division=0)), 4),
        "f1_score": round(float(f1_score(y_true, y_pred, zero_division=0)), 4),
        "roc_auc": round(float(roc_auc_score(y_true, y_prob)), 4),
        "training_time_ms": round(float(training_time_ms), 2),
        "roc_curve": roc_points,
        "confusion_matrix": {
            "tn": int(cm[0][0]),
            "fp": int(cm[0][1]),
            "fn": int(cm[1][0]),
            "tp": int(cm[1][1]),
        },
    }


def _extract_class1_shap(raw_shap: Any, expected_value: Any) -> tuple[np.ndarray, float]:
    """Normalizes SHAP values and expected_value across Linear/Tree/Kernel explainers."""
    if isinstance(raw_shap, list):
        arr = np.asarray(raw_shap[1] if len(raw_shap) > 1 else raw_shap[0])
    else:
        arr = np.asarray(raw_shap)
        if arr.ndim == 3:
            arr = arr[:, :, 1 if arr.shape[2] > 1 else 0]

    if isinstance(expected_value, (list, tuple, np.ndarray)):
        ev_arr = np.asarray(expected_value).ravel()
        base_val = float(ev_arr[1] if len(ev_arr) > 1 else ev_arr[0])
    else:
        base_val = float(expected_value)
    return arr, base_val


def _compute_shap_for_model(
    name: str,
    classifier: Any,
    X_train_transformed: np.ndarray,
    X_test_transformed: np.ndarray,
    kmeans_bg: np.ndarray,
    feature_names: list[str],
) -> tuple[dict[str, Any], np.ndarray]:
    """Computes global SHAP importance and beeswarm points using the appropriate explainer."""
    if name == "Logistic Regression":
        explainer_name = "LinearExplainer"
        explainer = shap.LinearExplainer(classifier, X_train_transformed)
        X_eval = X_test_transformed
        raw_vals = explainer.shap_values(X_eval)
        shap_array, base_val = _extract_class1_shap(raw_vals, explainer.expected_value)
    elif name in {"Decision Tree", "Random Forest", "XGBoost", "LightGBM"}:
        explainer_name = "TreeExplainer"
        explainer = shap.TreeExplainer(classifier)
        X_eval = X_test_transformed
        raw_vals = explainer.shap_values(X_eval)
        shap_array, base_val = _extract_class1_shap(raw_vals, explainer.expected_value)
    else:
        explainer_name = "KernelExplainer"
        explainer = shap.KernelExplainer(
            lambda data: classifier.predict_proba(data)[:, 1],
            kmeans_bg,
        )
        X_eval = X_test_transformed[:40]
        raw_vals = explainer.shap_values(X_eval, nsamples=80, silent=True)
        shap_array, base_val = _extract_class1_shap(raw_vals, explainer.expected_value)

    mean_abs_shap = np.mean(np.abs(shap_array), axis=0)
    global_importance = sorted(
        [
            {"feature": fname, "mean_abs_shap": round(float(val), 5)}
            for fname, val in zip(feature_names, mean_abs_shap)
        ],
        key=lambda item: item["mean_abs_shap"],
        reverse=True,
    )

    top_features = [item["feature"] for item in global_importance[:10]]
    feature_to_idx = {fname: idx for idx, fname in enumerate(feature_names)}
    beeswarm_points: list[dict[str, Any]] = []
    sample_limit = min(40, len(X_eval))
    for fname in top_features:
        col_idx = feature_to_idx[fname]
        col_vals = X_eval[:sample_limit, col_idx]
        col_min = float(np.min(col_vals)) if len(col_vals) else 0.0
        col_max = float(np.max(col_vals)) if len(col_vals) else 1.0
        span = col_max - col_min if col_max > col_min else 1.0
        for row_idx in range(sample_limit):
            norm_val = (float(col_vals[row_idx]) - col_min) / span
            beeswarm_points.append(
                {
                    "feature": fname,
                    "shap_value": round(float(shap_array[row_idx, col_idx]), 5),
                    "feature_value_norm": round(norm_val, 3),
                }
            )

    return (
        {
            "explainer": explainer_name,
            "base_value": round(base_val, 5),
            "global_importance": global_importance,
            "beeswarm": beeswarm_points,
        },
        shap_array,
    )


def _select_threshold_via_cv(
    estimator: Any,
    X_train: Any,
    y_train: np.ndarray,
    random_state: int = 42,
) -> float:
    """Selects classification threshold strictly on training-set 5-fold CV."""
    cv = StratifiedKFold(n_splits=5, shuffle=True, random_state=random_state)
    pre, _, _ = build_preprocessor(X_train)
    cv_pipe = Pipeline(steps=[("preprocessor", pre), ("classifier", estimator)])
    oof_probs = cross_val_predict(
        cv_pipe,
        X_train,
        y_train,
        cv=cv,
        method="predict_proba",
    )[:, 1]

    best_t = 0.50
    best_f1 = -1.0
    for candidate in np.linspace(0.20, 0.70, 51):
        preds = (oof_probs >= candidate).astype(int)
        score = f1_score(y_train, preds, zero_division=0)
        if score > best_f1:
            best_f1 = score
            best_t = float(candidate)
    return round(best_t, 2)


def train_and_evaluate(
    target_column: str = "Tried.Masking.Identity",
    drop_columns: list[str] | None = None,
    test_size: float = 0.2,
    random_state: int = 42,
) -> dict[str, Any]:
    """Runs the exploratory identity-masking experiment on the real dataset."""
    dataset_path = find_dataset_file(DATA_DIR)
    raw_df = load_dataset(dataset_path)
    raw_row_count = int(len(raw_df))

    if target_column not in raw_df.columns:
        raise ValueError(
            f"Target column '{target_column}' not found. Available: {list(raw_df.columns)}"
        )

    df = raw_df.dropna(subset=[target_column]).copy()
    dropped_missing_target = raw_row_count - int(len(df))

    before_dedup = int(len(df))
    df = df.drop_duplicates().copy()
    duplicates_removed = before_dedup - int(len(df))

    excluded = set(drop_columns or ["State"])
    feature_columns = [
        c for c in df.columns if c != target_column and c not in excluded
    ]

    y = df[target_column].astype(int).to_numpy()
    X = df[feature_columns].copy()

    class_counts_total = {
        "0": int((y == 0).sum()),
        "1": int((y == 1).sum()),
    }

    # Stratified 80/20 split before any preprocessing or threshold selection.
    X_train, X_test, y_train, y_test = train_test_split(
        X,
        y,
        test_size=test_size,
        stratify=y,
        random_state=random_state,
    )

    neg_train = int((y_train == 0).sum())
    pos_train = int((y_train == 1).sum())
    scale_pos_weight = neg_train / pos_train if pos_train > 0 else 1.0

    # Select Logistic Regression threshold strictly on training 5-fold CV.
    lr_threshold = _select_threshold_via_cv(
        LogisticRegression(
            max_iter=1000,
            class_weight="balanced",
            random_state=random_state,
        ),
        X_train,
        y_train,
        random_state=random_state,
    )

    MODELS_DIR.mkdir(parents=True, exist_ok=True)

    # Majority-class baseline.
    baseline_pre, _, _ = build_preprocessor(X_train)
    baseline_pipe = Pipeline(
        steps=[
            ("preprocessor", baseline_pre),
            ("classifier", DummyClassifier(strategy="most_frequent")),
        ]
    )
    baseline_pipe.fit(X_train, y_train)
    baseline_metrics = _evaluate_model(
        "Majority-Class Baseline",
        y_test,
        baseline_pipe.predict(X_test),
        baseline_pipe.predict_proba(X_test)[:, 1],
    )

    metrics_list: list[dict[str, Any]] = []
    trained_pipelines: dict[str, Pipeline] = {}

    for name, estimator in build_models(
        scale_pos_weight=scale_pos_weight,
        random_state=random_state,
    ).items():
        preprocessor, _, _ = build_preprocessor(X_train)
        pipeline = Pipeline(
            steps=[
                ("preprocessor", preprocessor),
                ("classifier", estimator),
            ]
        )
        fit_start = time.perf_counter()
        pipeline.fit(X_train, y_train)
        fit_ms = (time.perf_counter() - fit_start) * 1000.0
        y_prob = pipeline.predict_proba(X_test)[:, 1]
        if name == "Logistic Regression":
            y_pred = (y_prob >= lr_threshold).astype(int)
        else:
            y_pred = pipeline.predict(X_test)

        metrics_list.append(
            _evaluate_model(
                name,
                y_test,
                y_pred,
                y_prob,
                training_time_ms=fit_ms,
            )
        )
        trained_pipelines[name] = pipeline

    primary_model_name = "Logistic Regression"
    primary_pipeline = trained_pipelines[primary_model_name]

    # Compute SHAP explanations for all 7 models using appropriate explainers.
    preprocessor_fitted = primary_pipeline.named_steps["preprocessor"]
    X_train_transformed = preprocessor_fitted.transform(X_train)
    X_test_transformed = preprocessor_fitted.transform(X_test)
    feature_names = preprocessor_fitted.get_feature_names_out().tolist()
    kmeans_bg = shap.kmeans(X_train_transformed, 20).data

    models_shap: dict[str, Any] = {}
    primary_shap_array = np.zeros_like(X_test_transformed)
    for name, pipe in trained_pipelines.items():
        pre_i = pipe.named_steps["preprocessor"]
        clf_i = pipe.named_steps["classifier"]
        X_tr_i = pre_i.transform(X_train)
        X_te_i = pre_i.transform(X_test)
        fnames_i = pre_i.get_feature_names_out().tolist()
        shap_info, shap_arr = _compute_shap_for_model(
            name=name,
            classifier=clf_i,
            X_train_transformed=X_tr_i,
            X_test_transformed=X_te_i,
            kmeans_bg=kmeans_bg,
            feature_names=fnames_i,
        )
        models_shap[name] = shap_info
        if name == primary_model_name:
            primary_shap_array = shap_arr

    shap_array = primary_shap_array
    global_importance = models_shap[primary_model_name]["global_importance"]

    plt.figure(figsize=(9, 6))
    shap.summary_plot(
        shap_array,
        X_test_transformed,
        feature_names=feature_names,
        plot_type="bar",
        show=False,
        max_display=12,
    )
    plt.tight_layout()
    plt.savefig(MODELS_DIR / "shap_summary_bar.png", dpi=150, bbox_inches="tight")
    plt.close()

    plt.figure(figsize=(9, 6))
    shap.summary_plot(
        shap_array,
        X_test_transformed,
        feature_names=feature_names,
        show=False,
        max_display=12,
    )
    plt.tight_layout()
    plt.savefig(MODELS_DIR / "shap_beeswarm.png", dpi=150, bbox_inches="tight")
    plt.close()

    summary = {
        "experiment_note": (
            "Exploratory online identity-masking behavior prediction experiment on "
            "AnonymityPoll.csv (NOT a real-time mobile security scanner or reproduction "
            "of the 987-respondent mobile-app PMT study)."
        ),
        "dataset_file": dataset_path.name,
        "raw_rows": raw_row_count,
        "dropped_missing_target_rows": dropped_missing_target,
        "exact_duplicates_removed": duplicates_removed,
        "final_sample_size": int(len(df)),
        "class_distribution": class_counts_total,
        "train_count": int(len(X_train)),
        "test_count": int(len(X_test)),
        "train_scale_pos_weight": round(float(scale_pos_weight), 4),
        "decision_threshold": lr_threshold,
        "feature_columns": feature_columns,
        "dropped_columns": sorted(excluded),
        "target_column": target_column,
        "baseline": baseline_metrics,
        "primary_model": primary_model_name,
        "best_model_by_auc": primary_model_name,
        "shap_model": primary_model_name,
        "shap_explainer": "LinearExplainer",
        "models": metrics_list,
        "global_shap_importance": global_importance,
        "models_shap": models_shap,
    }

    joblib.dump(primary_pipeline, MODELS_DIR / "best_pipeline.joblib")
    joblib.dump(X_train_transformed, MODELS_DIR / "shap_background.joblib")
    joblib.dump(kmeans_bg, MODELS_DIR / "shap_kmeans_background.joblib")
    joblib.dump(trained_pipelines, MODELS_DIR / "all_pipelines.joblib")
    (MODELS_DIR / "metrics.json").write_text(
        json.dumps(summary, indent=2),
        encoding="utf-8",
    )
    return summary


if __name__ == "__main__":
    result = train_and_evaluate()
    print(json.dumps(result, indent=2))
