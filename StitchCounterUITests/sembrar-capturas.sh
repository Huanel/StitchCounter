#!/bin/sh
# Carga los proyectos de ejemplo de las capturas del App Store en un
# simulador y deja la barra de estado prolija (9:41, batería llena).
#
# Uso: StitchCounterUITests/sembrar-capturas.sh <udid-del-simulador>
# El simulador tiene que estar prendido y la app instalada al menos una vez.
# Borra los proyectos que hubiera en ese simulador.
#
# El JSON sale del modelo real (StitchProject); si el modelo cambia de
# formato, hay que regenerarlo.
set -eu

DEVICE="${1:?Pasá el UDID del simulador (xcrun simctl list devices)}"

PROJECTS='[{"status":"inProgress","name":"Bufanda de invierno","viewMode":"simple","notes":"","isFavorite":true,"layout":[{"progress":{"_0":{"rows":{}}}},{"counter":{"_0":{"rows":{}}}},{"progress":{"_0":{"stitches":{}}}},{"counter":{"_0":{"stitches":{}}}},{"counter":{"_0":{"extra":{"_0":"C0105E00-0000-4000-8000-000000000001"}}}},{"progress":{"_0":{"extra":{"_0":"C0105E00-0000-4000-8000-000000000001"}}}}],"extraCounters":[{"id":"C0105E00-0000-4000-8000-000000000001","goal":6,"count":3,"name":"Cambios de color"}],"rowGoal":120,"updatedAt":"2026-12-02T10:00:00Z","stitchCount":18,"stitchGoal":32,"rowCount":47,"id":"B0FA4DA0-0000-4000-8000-000000000001","rowCounterName":"Vueltas","stitchCounterName":"Puntos"},{"layout":[],"viewMode":"complete","name":"Gorro para Lu","stitchCount":64,"notes":"Lana merino color mostaza, aguja circular de 4 mm. Elástico 2x2 las primeras 10 vueltas.","extraCounters":[],"rowGoal":40,"rowCounterName":"Vueltas","id":"60220000-0000-4000-8000-000000000002","isFavorite":false,"stitchCounterName":"Puntos","rowCount":12,"updatedAt":"2026-12-01T18:00:00Z","status":"inProgress"},{"viewMode":"simple","stitchCounterName":"Puntos","layout":[],"notes":"","status":"inProgress","isFavorite":false,"rowCounterName":"Vueltas","updatedAt":"2026-11-29T15:00:00Z","id":"3ED1A500-0000-4000-8000-000000000003","stitchCount":22,"rowCount":8,"extraCounters":[],"name":"Medias rayadas"},{"rowCount":210,"updatedAt":"2026-11-20T12:00:00Z","layout":[],"name":"Manta de retazos","viewMode":"simple","status":"finished","rowCounterName":"Vueltas","isFavorite":false,"rowGoal":210,"extraCounters":[],"id":"3A27A000-0000-4000-8000-000000000004","stitchCount":0,"notes":"","stitchCounterName":"Puntos"}]'

xcrun simctl terminate "$DEVICE" com.mar.StitchCounter 2>/dev/null || true
xcrun simctl spawn "$DEVICE" defaults write com.mar.StitchCounter stitchProjects \
    -data "$(printf '%s' "$PROJECTS" | xxd -p | tr -d '\n')"
xcrun simctl spawn "$DEVICE" defaults delete com.mar.StitchCounter stitchTombstones 2>/dev/null || true
xcrun simctl status_bar "$DEVICE" override \
    --time 9:41 --batteryState charged --batteryLevel 100 \
    --wifiBars 3 --cellularMode active --cellularBars 4
echo "Listo: 4 proyectos de ejemplo cargados en $DEVICE"
