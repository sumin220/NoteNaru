.PHONY: build test

build:
	bash scripts/build.sh

test:
	bash scripts/test.sh

.PHONY: release-key release release-check
release-key:
	bash -c 'source scripts/env.sh; python3 scripts/release-key.py'

release:
	bash scripts/release.sh

release-check:
	bash -c 'source scripts/env.sh; python3 scripts/verify-release.py'

.PHONY: store-assets
store-assets:
	swift scripts/make-store-assets.swift
	python3 scripts/png_rgb.py docs/release/assets/feature-1024x500.png
