# Provides one set of commands for contributors and CI to verify the complete project.
.PHONY: check format format-check lint syntax test tools check-keychain

check:
	./tools/check.sh

format:
	./tools/format.sh

format-check:
	./tools/format.sh --check

lint:
	./tools/lint.sh

syntax:
	./tools/syntax.sh

test:
	./tools/test.sh

tools:
	./tools/check-tools.sh

check-keychain:
	./tools/check-keychain.sh
