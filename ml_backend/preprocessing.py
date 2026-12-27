"""Data loading and preprocessing for the Privacy Guard survey dataset."""

from __future__ import annotations

from pathlib import Path
from typing import Any

import numpy as np
import pandas as pd
from sklearn.compose import ColumnTransformer
from sklearn.impute import SimpleImputer
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import OneHotEncoder, StandardScaler

# Canonical feature keys aligned with the research paper:
# 5 PMT psychological factors + 4 application-level contextual factors.
DEFAULT_FEATURE_KEYS = [
    "perceived_severity",
    "perceived_vulnerability",
    "self_efficacy",
    "response_efficacy",
    "response_cost",
    "privacy_policy_readability",
    "electronic_word_of_mouth",
    "app_sensitivity",
    "permission_request_depth",
]


def find_dataset_file(data_dir: Path) -> Path:
    """Finds the first real .csv or .xlsx dataset in [data_dir]."""
    if not data_dir.exists():
        raise FileNotFoundError(f"Dataset directory not found: {data_dir}")

    candidates = sorted(
        [
            p
            for p in data_dir.iterdir()
            if p.is_file() and p.suffix.lower() in {".csv", ".xlsx", ".xls"}
        ]
    )
    if not candidates:
        raise FileNotFoundError(
            f"No .csv or .xlsx dataset found in {data_dir}. "
            "Place the 987-respondent survey file there before training."
        )
    return candidates[0]


def load_dataset(file_path: Path) -> pd.DataFrame:
    """Loads a real CSV or Excel survey dataset without fabricating data."""
    suffix = file_path.suffix.lower()
    if suffix == ".csv":
        df = pd.read_csv(file_path)
    elif suffix in {".xlsx", ".xls"}:
        df = pd.read_excel(file_path)
    else:
        raise ValueError(f"Unsupported dataset format: {suffix}")

    if df.empty:
        raise ValueError(f"Dataset file {file_path.name} is empty.")

    # Normalize whitespace around column names.
    df.columns = [str(col).strip() for col in df.columns]
    return df


def build_preprocessor(
    X: pd.DataFrame,
) -> tuple[ColumnTransformer, list[str], list[str]]:
    """Creates a scikit-learn ColumnTransformer for numeric & categorical columns."""
    numeric_cols = X.select_dtypes(include=[np.number, "bool"]).columns.tolist()
    categorical_cols = [c for c in X.columns if c not in numeric_cols]

    numeric_pipeline = Pipeline(
        steps=[
            ("imputer", SimpleImputer(strategy="median")),
            ("scaler", StandardScaler()),
        ]
    )
    categorical_pipeline = Pipeline(
        steps=[
            ("imputer", SimpleImputer(strategy="most_frequent")),
            (
                "encoder",
                OneHotEncoder(handle_unknown="ignore", sparse_output=False),
            ),
        ]
    )

    transformers: list[tuple[str, Any, list[str]]] = []
    if numeric_cols:
        transformers.append(("num", numeric_pipeline, numeric_cols))
    if categorical_cols:
        transformers.append(("cat", categorical_pipeline, categorical_cols))

    preprocessor = ColumnTransformer(
        transformers=transformers,
        remainder="drop",
        verbose_feature_names_out=False,
    )
    return preprocessor, numeric_cols, categorical_cols
