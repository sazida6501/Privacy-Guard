# Contributing to Privacy Guard

Thank you for your interest in contributing to **Privacy Guard**!

## Development Workflow
1. Fork the repository and create a feature branch from `main`.
2. Ensure all code follows `analysis_options.yaml` (`flutter analyze` must pass with zero issues).
3. Run the full test suites before opening a pull request:
   - Flutter: `flutter test`
   - Flask ML Backend: `cd ml_backend && pytest tests/test_api.py -v`
4. Never commit `.env` files, API secrets, keystores (`.jks`, `.keystore`), `key.properties`, or Firebase service-account private keys.
