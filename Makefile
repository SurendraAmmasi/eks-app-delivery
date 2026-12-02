.PHONY: help test lint run build helm-lint tf-check up down

help:            ## Show available commands
	@grep -E '^[a-z-]+:.*##' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  %-12s %s\n", $$1, $$2}'

test:            ## Run unit tests
	cd app && pytest -q

lint:            ## Lint and format-check Python
	cd app && ruff check . && ruff format --check .

run:             ## Run the API locally on :8000
	cd app && uvicorn main:app --reload

build:           ## Build the container image locally
	docker build -t pulse-api:local app

helm-lint:       ## Lint and render the Helm chart
	helm lint helm/pulse-api --strict && helm template pulse-api helm/pulse-api > /dev/null

tf-check:        ## terraform fmt + validate (no AWS calls)
	terraform fmt -check -recursive terraform
	cd terraform/infra && terraform init -backend=false -input=false >/dev/null && terraform validate

up:              ## Create everything on AWS (costs money while running)
	./scripts/bootstrap.sh

down:            ## Destroy everything on AWS except the state bucket
	./scripts/teardown.sh
