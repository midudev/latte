APP := build/Latte.app
DERIVED := build/DerivedData

.PHONY: build debug run install clean

## Compila la versión Release en build/Latte.app
build:
	xcodebuild -project Latte.xcodeproj -scheme Latte -configuration Release \
		-derivedDataPath $(DERIVED) build | grep -E "error:|warning:|BUILD" || true
	rm -rf $(APP)
	cp -R $(DERIVED)/Build/Products/Release/Latte.app $(APP)
	@echo "→ $(APP)"

## Compila y abre la versión Debug con el panel desplegado
debug:
	xcodebuild -project Latte.xcodeproj -scheme Latte -configuration Debug \
		-derivedDataPath $(DERIVED) build | grep -E "error:|warning:|BUILD" || true
	-pkill -x Latte
	$(DERIVED)/Build/Products/Debug/Latte.app/Contents/MacOS/Latte --show-panel &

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

clean:
	rm -rf build
