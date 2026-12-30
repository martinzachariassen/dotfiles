CLAUDE_SCRIPTS := modules/claude-code/home/.claude/statusline.sh \
	modules/claude-code/home/.claude/hooks/git-guard.sh \
	modules/claude-code/home/.claude/hooks/keep-awake.sh
SHIPPED := install.sh uninstall.sh bin/dot lib/*.sh core/*.sh \
	modules/*/apply.sh modules/*/doctor.sh modules/*/remove.sh $(CLAUDE_SCRIPTS)
FORMATTED := install.sh uninstall.sh bin/dot lib/*.sh core/*.sh modules/*/*.sh \
	$(CLAUDE_SCRIPTS) tests/helper.bash

SHFMT_FLAGS := -i 2 -ci

.PHONY: check check-pr lint fmt fmt-check test brew-audit

check:
	@$(MAKE) --no-print-directory -j3 lint fmt-check test

# Plain `make`, not $(MAKE): that would run this recipe, post included, under `make -n`.
check-pr:
	@set -e; \
	refuse() { echo "check-pr: $$1; no status posted" >&2; exit 1; }; \
	dirty=$$(git status --porcelain); \
	[ -z "$$dirty" ] || refuse "uncommitted changes"; \
	sha=$$(git rev-parse HEAD); \
	head=$$(gh pr view --json headRefOid --jq .headRefOid) || refuse "no pull request found"; \
	[ "$$head" = "$$sha" ] || refuse "HEAD is not the pull request's head; push or pull first"; \
	state=success; \
	make --no-print-directory check || state=failure; \
	dirty=$$(git status --porcelain); now=$$(git rev-parse HEAD); \
	[ -z "$$dirty" ] && [ "$$now" = "$$sha" ] || refuse "the checkout changed during the run"; \
	gh api --silent "repos/{owner}/{repo}/statuses/$$sha" -f context=check \
		-f state="$$state" -f description="make check, run locally"; \
	echo "==> check: $$state on $$sha"; \
	[ "$$state" = success ]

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
