CLAUDE_SCRIPTS := modules/claude-code/home/.claude/statusline.sh \
	modules/claude-code/home/.claude/hooks/git-guard.sh \
	modules/claude-code/home/.claude/hooks/keep-awake.sh
SHIPPED := install.sh uninstall.sh bin/dot lib/*.sh core/*.sh \
	modules/*/apply.sh modules/*/doctor.sh modules/*/remove.sh $(CLAUDE_SCRIPTS)
FORMATTED := install.sh uninstall.sh bin/dot lib/*.sh core/*.sh modules/*/*.sh \
	$(CLAUDE_SCRIPTS) tests/helper.bash

SHFMT_FLAGS := -i 2 -ci

.PHONY: check lint fmt fmt-check test brew-audit

check:
	@$(MAKE) --no-print-directory -j3 lint fmt-check test

lint:
	@echo "==> shellcheck"
	@shellcheck -x $(SHIPPED)

fmt:
	@echo "==> shfmt (writing)"
	@shfmt -w $(SHFMT_FLAGS) $(FORMATTED)

fmt-check:
	@echo "==> shfmt"
	@shfmt -d $(SHFMT_FLAGS) $(FORMATTED)

# Each file's output is held until it ends, so parallel files never interleave.
test:
	@echo "==> bats"
	@ls -S tests/*.bats | xargs -P "$$(sysctl -n hw.ncpu)" -n1 \
		sh -c 'out=$$(bats "$$1" 2>&1); s=$$?; printf "%s\n" "$$out"; exit $$s' bats

# Not part of `check`: it needs the network and its verdict changes with Homebrew.
brew-audit:
	@echo "==> brew audit"
	@DOT_BREW_AUDIT=1 bats tests/brewfiles.bats
