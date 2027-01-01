.PHONY: app install clean

app:
	@bash scripts/build_app.sh

install: app
	@cp -R build/EarPodsVoice.app /Applications/
	@echo "Installed to /Applications/EarPodsVoice.app"

clean:
	@rm -rf build dist
