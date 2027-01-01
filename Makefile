APP := build/Latte.app
DERIVED := build/DerivedData

.PHONY: build debug test run install dmg release clean

## Compila la versión Release en build/Latte.app, solo para este Mac (el DMG es universal)
build:
	xcodebuild -project Latte.xcodeproj -scheme Latte -configuration Release \
		-derivedDataPath $(DERIVED) ONLY_ACTIVE_ARCH=YES build | grep -E "error:|warning:|BUILD" || true
	rm -rf $(APP)
	cp -R $(DERIVED)/Build/Products/Release/Latte.app $(APP)
	@echo "→ $(APP)"

## Compila y abre la versión Debug con el panel desplegado
debug:
	xcodebuild -project Latte.xcodeproj -scheme Latte -configuration Debug \
		-derivedDataPath $(DERIVED) build | grep -E "error:|warning:|BUILD" || true
	-pkill -x Latte
	$(DERIVED)/Build/Products/Debug/Latte.app/Contents/MacOS/Latte --show-panel &

## Ejecuta los tests. Solo compila Model/, System/ y LatteTests/, sin la interfaz ni abrir
## Latte, y los lanza con xctest: xcodebuild tarda varios segundos más en arrancarlos.
test:
	@xcodebuild -project Latte.xcodeproj -scheme Latte -configuration Debug \
		-destination "platform=macOS,arch=$$(uname -m)" -derivedDataPath $(DERIVED) -quiet build-for-testing
	@out=$$(xcrun xctest $(DERIVED)/Build/Products/Debug/LatteTests.xctest 2>&1); status=$$?; \
		echo "$$out" | grep -E "recorded an issue|failed|error:|Test run with" || { echo "$$out"; exit 1; }; \
		exit $$status

## Abre la versión Release
run: build
	-pkill -x Latte
	open $(APP)

## Copia Latte a /Applications, cierra Caffeine y la abre al iniciar sesión
install: build
	-pkill -x Latte
	-pgrep -xq Caffeine && osascript -e 'quit app id "net.domzilla.caffeine"'
	rm -rf /Applications/Latte.app
	cp -R $(APP) /Applications/Latte.app
	open /Applications/Latte.app --args --launch-at-login

## Empaqueta la versión Release en dist/ (DMG, zip y SHA-256), igual que GitHub Actions
dmg:
	scripts/package.sh

## Publica una versión: make release VERSION=1.0.1
## Crea la etiqueta v1.0.1 y la sube; GitHub Actions compila y crea la release.
release:
	@echo "$(VERSION)" | grep -Eq '^[0-9]+\.[0-9]+(\.[0-9]+)?(-[0-9A-Za-z.]+)?$$' || { echo "Uso: make release VERSION=1.0.1"; exit 1; }
	@test -z "$$(git status --porcelain)" || { echo "Hay cambios sin confirmar"; exit 1; }
	@test "$$(git branch --show-current)" = main || { echo "Las versiones salen de main"; exit 1; }
	git push origin main
	git tag -a v$(VERSION) -m "Latte $(VERSION)"
	git push origin v$(VERSION)
	@echo "→ https://github.com/midudev/latte/actions"

clean:
	rm -rf build dist
