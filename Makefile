SHELL := /bin/bash

CARGO ?= cargo
PACKAGE := primary
WASM_TARGET := wasm32v1-none
DOCS_PYTHON ?= python3

.PHONY: all build test fmt fmt-check clippy verify clean deploy-testnet docs docs-serve

all: verify

build:
	@bash scripts/build.sh

test:
	$(CARGO) test --workspace --all-targets --locked

fmt:
	$(CARGO) fmt --all

fmt-check:
	$(CARGO) fmt --all -- --check

clippy:
	$(CARGO) clippy --workspace --all-targets --locked -- -D warnings

verify: fmt-check clippy test build

clean:
	$(CARGO) clean
	rm -rf artifacts

deploy-testnet: build
	@bash scripts/deploy_testnet.sh

docs:
	$(DOCS_PYTHON) scripts/build_docs_site.py --out .docs-site
	$(DOCS_PYTHON) -m mkdocs build --strict

docs-serve:
	$(DOCS_PYTHON) scripts/build_docs_site.py --out .docs-site
	$(DOCS_PYTHON) -m mkdocs serve
