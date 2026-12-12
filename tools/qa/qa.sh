#!/usr/bin/env bash
set -euo pipefail
python3 -m unittest discover -s tools/qa -p 'test*.py'
python3 -m unittest discover -s tools/qa -p '*_test.py'
for script in tools/qa/*.sh; do bash -n "$script"; done
