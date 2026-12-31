#!/bin/bash
# Sourced by receive_sat.sh and redecode.sh (v1.20.0).
#
# sstv_add LABEL: sstv_decode.py's lines on stdin to the pass's pictures <base>-SSTV_n.jpg (+ thumbs),
# numbered on from N_SSTV. Needs IMAGE_FILE_BASE, IMAGE_THUMB_BASE, IMAGE_PROC_DIR and CONVERT.
sstv_add() {
  local line png info
  while read -r line; do
    [ -n "$line" ] || continue
    png=$(python3 -c 'import json,sys; print(json.loads(sys.argv[1])["file"])' "$line" 2>/dev/null)
    [ -f "$png" ] || continue
    info=$(python3 -c 'import json,sys; d=json.loads(sys.argv[1]); print(d["mode"], d["rows"], "rows", "complete" if d["complete"] else "partial")' "$line")
    N_SSTV=$((N_SSTV + 1))
    $CONVERT "$png" -quality 95 "${IMAGE_FILE_BASE}-SSTV_${N_SSTV}.jpg" >> "$DOWNLINK_LOG" 2>&1
    "$IMAGE_PROC_DIR/thumbnail.sh" 300 "${IMAGE_FILE_BASE}-SSTV_${N_SSTV}.jpg" "${IMAGE_THUMB_BASE}-SSTV_${N_SSTV}.jpg" >> "$DOWNLINK_LOG" 2>&1
    log "SSTV picture ${N_SSTV} ($1): ${info}" "INFO"
  done
}
