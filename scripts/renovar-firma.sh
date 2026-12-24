#!/bin/sh
# Renueva la firma de la app instalada. Los perfiles de aprovisionamiento de un equipo personal
# gratuito vencen a los 7 días y macOS mata la app al abrirla ("Code Signature Invalid").
# Xcode reutiliza el perfil en caché mientras no venza, así que primero se borran los de esta app
# para que emita unos nuevos; luego se recompila y se reinstala.
#
#   ./scripts/renovar-firma.sh              renueva ahora
#   ./scripts/renovar-firma.sh --instalar   programa la renovación con launchd (miércoles y domingo
#                                           13:00: con una vez por semana no quedaría margen)
set -e
cd "$(dirname "$0")/.."

LABEL=com.diego.wispr-renovar-firma
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
LOG="$HOME/Library/Logs/wispr-renovar-firma.log"

if [ "$1" = "--instalar" ]; then
    cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key>
	<string>$LABEL</string>
	<key>ProgramArguments</key>
	<array>
		<string>/bin/sh</string>
		<string>-c</string>
		<string>"\$0" || osascript -e 'display notification "Falló la renovación de la firma. Revisa ~/Library/Logs/wispr-renovar-firma.log" with title "Whisper Money"'</string>
		<string>$PWD/scripts/renovar-firma.sh</string>
	</array>
	<key>EnvironmentVariables</key>
	<dict>
		<key>PATH</key>
		<string>/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin</string>
	</dict>
	<key>StandardOutPath</key>
	<string>$LOG</string>
	<key>StandardErrorPath</key>
	<string>$LOG</string>
	<key>StartCalendarInterval</key>
	<array>
		<dict>
			<key>Weekday</key>
			<integer>0</integer>
			<key>Hour</key>
			<integer>13</integer>
			<key>Minute</key>
			<integer>0</integer>
		</dict>
		<dict>
			<key>Weekday</key>
			<integer>3</integer>
			<key>Hour</key>
			<integer>13</integer>
			<key>Minute</key>
			<integer>0</integer>
		</dict>
	</array>
</dict>
</plist>
EOF
    launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
    launchctl bootstrap "gui/$(id -u)" "$PLIST"
    echo "Programado: $PLIST"
    exit
fi

export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
APP=.build/xcode/Build/Products/Debug/WhisperMoney.app

echo "== $(date) =="
for perfil in "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"/*.provisionprofile; do
    [ -e "$perfil" ] || continue
    case "$(security cms -D -i "$perfil" 2>/dev/null | plutil -extract Name raw -o - -)" in
        *mx.diego.wisprmac*) rm "$perfil" ;;
    esac
done

xcodegen generate --quiet
xcodebuild -project WhisperMac.xcodeproj -scheme WhisperMac -derivedDataPath .build/xcode \
    -allowProvisioningUpdates -quiet build

pkill -x WhisperMoney || true
ditto "$APP" /Applications/WhisperMoney.app
codesign --verify --deep --strict /Applications/WhisperMoney.app
# Copia instalada con el nombre anterior: comparte bundle ID con la nueva.
pkill -x WisprMoney || true
rm -rf /Applications/WisprMoney.app
# WidgetKit cachea la extensión vieja si no cambia la versión.
pkill -f BudgetsWidget.appex || true
killall chronod || true
open -gj /Applications/WhisperMoney.app

echo "Firma renovada; vence $(security cms -D -i "$APP/Contents/embedded.provisionprofile" 2>/dev/null \
    | plutil -extract ExpirationDate raw -o - -)"
