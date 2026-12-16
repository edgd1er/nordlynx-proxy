.PHONY: help lint build gh-run gh-watch

# Use bash for inline if-statements in arch_patch target
SHELL:=bash
NEWVERSION := $(shell grep -oE 'changelog.: .+' README.md | cut -f2 -d' ')

# Enable BuildKit for Docker build
export DOCKER_BUILDKIT:=1
export COMPOSE_DOCKER_CLI_BUILD:=1
export NORDVPN_PACKAGE:=https://repo.nordvpn.com/deb/nordvpn/debian/dists/stable/main/binary-amd64/Packages

# https://marmelab.com/blog/2016/02/29/auto-documented-makefile.html
help: ## generate help list
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | sort | awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-30s\033[0m %s\n", $$1, $$2}'

lint: ## stop all containers
	@echo "lint dockerfile ..."
	docker run -i --rm hadolint/hadolint < Dockerfile

build: ## build image
	@echo "build image ..."
	docker compose build

run: ## run container
	@echo "run container"
	docker compose up

check: ## check Version
	@LV=$$(grep -oP "(?<=changelog\): )[^ ]+" README.md) ; \
	echo "local  version: $${LV}" ; \
	NV=$$(curl -Ls "${NORDVPN_PACKAGE}" | grep -oP "(?<=Version: )(.*)" | sort -t. -n -k1,1 -k2,2 -k3,3 | tail -1) ;\
	echo "remote version: $${NV}" ;\
	echo "NEWVERSION: $${NV}" ; \
	sed -i -E "s/VERSION:.*/VERSION: $${NV}/" compose.yml ; \
	sed -i -E "s/VERSION=.*/VERSION=$${NV}/" Dockerfile ; \
	grep -HE 'VERSION[:=].+' Dockerfile compose.yml ; \
	sed -i "s/$$LV/$$NV/g" README.md ; \
	grep -HoPm1 'nordvpn_[^(]+' README.md

actcheck: ## GHA check nordvpn app version
	@act -r -j check_version -P ubuntu-latest=nektos/act-environments-ubuntu:20.04

# GitHub CLI: launch buildPush_debian & buildPush_ubuntu workflows on dev
# usage: make gh-run            (mypush=false, build only)
#        make gh-run MYPUSH=true (build + push images)
MYPUSH ?= false

gh-run: ## launch buildPush_debian and buildPush_ubuntu workflows on dev
	gh workflow run buildPush_debian.yml --ref dev -f mypush=$(MYPUSH)
	gh workflow run buildPush_ubuntu.yml --ref dev -f mypush=$(MYPUSH)

gh-watch: ## watch workflows currently running on dev
	@gh run list --branch dev --limit 10 ; \
	for id in $$(gh run list --branch dev --status in_progress --status queued --limit 10 --json databaseId --jq '.[].databaseId'); do \
		echo "watching run $$id ..." ; \
		gh run watch $$id ; \
	done