#!/usr/bin/env bash
set -e

# Mount path RunPod gives you, e.g. /runpod-volume
export ROOT_DIR=/runpod-volume/models
export TRAILER_OUTPUT_DIR=/runpod-volume/trailers
export TOOLS_DIR=/workspace/tools
export COMFY_DIR=/workspace/ComfyUI

# One-time setup: create symlinks, skip downloads if files exist
bash "$TOOLS_DIR/filmforge_setup.sh" "$ROOT_DIR"

# Start ComfyUI on 8188
cd "$COMFY_DIR"
python main.py --listen 0.0.0.0 --port 8188