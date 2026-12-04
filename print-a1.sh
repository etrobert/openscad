#!/usr/bin/env bash
# Slice an STL or 3MF and send it to the Bambu A1 over LAN, optionally starting
# the print. An STL gets OrcaSlicer's bundled Bambu profiles (A1, 0.4 nozzle,
# 0.12mm High Quality, PLA Basic, textured plate). A 3MF (e.g. a MakerWorld
# profile) is sliced by Bambu Studio with the project's own settings and layout.
#
#   ./print-a1.sh model.stl                     # slice + upload only
#   ./print-a1.sh model.stl --start             # slice + upload + start printing
#   ./print-a1.sh project.3mf --plate 2 --start # print plate 2 of a project
#
# The LAN access code is read from $A1_ACCESS_CODE or /run/agenix/a1-access-code.
# Note: mid-print pauses for magnet inserts are not supported here — designs
# that need a pause must go through Bambu Studio by hand.

set -euo pipefail

host=${A1_HOST:-192.168.0.101}
serial=${A1_SERIAL:-03900D613106171}
code=${A1_ACCESS_CODE:-$(cat /run/agenix/a1-access-code)}

model=$1
shift
plate=1
start=
while [ $# -gt 0 ]; do
  case $1 in
  --plate) plate=$2 && shift 2 ;;
  --start) start=1 && shift ;;
  *) echo "unknown argument: $1" >&2 && exit 1 ;;
  esac
done

# MakerWorld file names contain spaces and '+', which break the FTPS URL.
name=${model##*/}
name=${name%.*}
name=${name//[^A-Za-z0-9._-]/-}
work=$(mktemp --directory)
trap 'rm -rf "$work"' EXIT

case $model in
*.stl)
  profiles=$(nix path-info nixpkgs#orca-slicer)/share/OrcaSlicer/profiles/BBL
  nix run nixpkgs#orca-slicer -- \
    --load-settings "$profiles/machine/Bambu Lab A1 0.4 nozzle.json;$profiles/process/0.12mm High Quality @BBL A1.json" \
    --load-filaments "$profiles/filament/Bambu PLA Basic @BBL A1.json" \
    --curr-bed-type "Textured PEI Plate" \
    --orient 0 --arrange 1 --slice 0 \
    --export-3mf "$work/$name.gcode.3mf" \
    "$model"
  ;;
*.3mf)
  NIXPKGS_ALLOW_UNFREE=1 nix run --impure nixpkgs#bambu-studio -- \
    --slice "$plate" \
    --export-3mf "$work/$name.gcode.3mf" \
    "$model"
  ;;
*) echo "unsupported file: $model" >&2 && exit 1 ;;
esac

grep --max-count=1 "total estimated time" <(nix shell nixpkgs#unzip --command unzip -p "$work/$name.gcode.3mf" "Metadata/plate_$plate.gcode")

nix shell nixpkgs#curl --command curl --silent --insecure --user "bblp:$code" \
  --upload-file "$work/$name.gcode.3mf" "ftps://$host:990/$name.gcode.3mf"
echo "uploaded $name.gcode.3mf"

if [ -n "$start" ]; then
  echo | nix shell nixpkgs#openssl --command openssl s_client -connect "$host:8883" -showcerts 2>/dev/null |
    awk '/BEGIN CERT/{n++} n>=1{print}' >"$work/ca.pem"

  payload=$(
    cat <<EOF
{"print": {"sequence_id": "0", "command": "project_file",
  "param": "Metadata/plate_$plate.gcode", "url": "file:///sdcard/$name.gcode.3mf",
  "subtask_name": "$name", "project_id": "0", "profile_id": "0",
  "task_id": "0", "subtask_id": "0", "md5": "", "timelapse": false,
  "bed_type": "auto", "bed_levelling": true, "flow_cali": false,
  "vibration_cali": true, "layer_inspect": false, "use_ams": false}}
EOF
  )
  nix shell nixpkgs#mosquitto --command mosquitto_pub -h "$host" -p 8883 \
    -u bblp -P "$code" --cafile "$work/ca.pem" --insecure \
    -t "device/$serial/request" -m "$payload"
  echo "print started: $name plate $plate"
fi
