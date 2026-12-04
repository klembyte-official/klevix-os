# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Klembyte
#
# Build targets. Targets marked (container) need the build container:
#   build/container.sh make iso         (Linux, WSL2, Git Bash)
#   .\build\container.ps1 make iso      (PowerShell)

SHELL := /bin/bash
.DEFAULT_GOAL := help

SHELL_SCRIPTS := $(shell git ls-files '*.sh' 'tools/git-hooks/*' 'packages/*/prepare' 'packages/*/files/usr/libexec/klevix/*' 'tests/budget/guest/klevix-budget-probe' 'tests/install/guest/klevix-test-check' 'tests/rdp/guest/klevix-rdp-test' 'packages/*/files/usr/bin/*' 'packages/klevix-cli/files/usr/lib/klevix-cli/remote-desktop-password' 2>/dev/null)
PYTHON_DIRS := tests installer cli

.PHONY: help
help: ## List targets
	@grep -E '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk -F':.*## ' '{ printf "  %-14s %s\n", $$1, $$2 }'

.PHONY: packages
packages: ## Build the Debian packages into out/debs (container)
	build/packages.sh

.PHONY: repo
repo: packages ## Build the signed apt repository into out/apt (container)
	build/repo.sh

.PHONY: iso
iso: packages ## Build the ISO into out/iso (container, root)
	build/iso/build.sh

.PHONY: release-assets
release-assets: ## Sign the ISO: out/iso/*.sha256 and *.sig (container)
	build/release/sign-iso.sh

.PHONY: smoke
smoke: ## Boot the ISO in QEMU (BIOS and UEFI) and wait for the installer
	python3 tests/qemu/smoke_iso.py --iso "$$(ls -1 out/iso/*.iso | head -n1)"

.PHONY: install-test
install-test: ## Install the ISO unattended in QEMU, then boot, update and roll back
	python3 tests/install/autoinstall_vm.py --iso "$$(ls -1 out/iso/*.iso | head -n1)" --disk out/test/klevix-installed.qcow2

.PHONY: budget
budget: ## Boot an installed disk image and check the performance budget
	python3 tests/budget/run_budget.py --disk out/test/klevix-installed.qcow2

.PHONY: lint
lint: ## Shell, Python and workflow lint (strict)
	shellcheck --severity=style $(SHELL_SCRIPTS)
	shfmt -d -i 4 -ci $(SHELL_SCRIPTS)
	ruff check $(PYTHON_DIRS)
	ruff format --check $(PYTHON_DIRS)

.PHONY: format
format: ## Apply the formatters
	shfmt -w -i 4 -ci $(SHELL_SCRIPTS)
	ruff format $(PYTHON_DIRS)

.PHONY: test
test: ## Unit tests (harness, installer, CLI)
	python3 -m unittest discover -s tests -p 'test_*.py' -t .
	cd installer && PYTHONPATH=src python3 -m unittest discover -s tests -t .
	cd cli && PYTHONPATH=src python3 -m unittest discover -s tests -t .

.PHONY: check-commits
check-commits: ## Authorship check over the commit history
	tools/check-commit-messages.sh

.PHONY: changelog
changelog: ## Regenerate CHANGELOG.md from Conventional Commits (needs git-cliff)
	git cliff --output CHANGELOG.md

.PHONY: clean
clean: ## Remove build output
	rm -rf out
