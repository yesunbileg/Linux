PYTHON ?= python3

.PHONY: check test validate

check: test validate

test:
	PYTHONDONTWRITEBYTECODE=1 $(PYTHON) -m unittest discover -s tests -v

validate:
	PYTHONDONTWRITEBYTECODE=1 $(PYTHON) ../02-GUI-DESIGN/tools/validate_qml_source.py
	PYTHONDONTWRITEBYTECODE=1 $(PYTHON) ../02-GUI-DESIGN/tools/validate_qml_imports.py
	git -C ../.. --no-pager diff --check
