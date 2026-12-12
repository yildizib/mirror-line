#!/usr/bin/env bash
set -euo pipefail
python3 -m unittest discover -s tools/qa -p 'test_validate_records.py'
python3 tools/qa/validate_records.py
