.DEFAULT_GOAL := help
.PHONY: help init check

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-8s\033[0m %s\n", $$1, $$2}'

init: ## Install the git hooks (needs pre-commit)
	pre-commit install

check: ## Run the quick checks
	pre-commit run --all-files
	terraform -chdir=terraform fmt -check -recursive
	terraform -chdir=terraform init -input=false -backend=false >/dev/null
	terraform -chdir=terraform validate
	terraform -chdir=terraform test
	cd ansible && ansible-lint --offline
