#!/usr/bin/env bash
set -euo pipefail

# ======================================
# Filmforge / ComfyUI setup script
# - Installs ComfyUI_IPAdapter_plus node
# - Downloads core models + IP-Adapter weights + Flux2
# - Sets up Filmforge symlinks + FilmforgeStitch node
# - Restarts ComfyUI on port 8188
# ======================================

START_TS=$(date +%s)

ROOT_DIR="${1:-/workspace/ComfyUI/models}"
COMFY_DIR="${COMFY_DIR:-/workspace/ComfyUI}"
TRAILER_OUTPUT_DIR="${TRAILER_OUTPUT_DIR:-/workspace/trailer_output}"
TOOLS_DIR="${TOOLS_DIR:-/workspace/tools}"
CUSTOM_NODES_DIR="${CUSTOM_NODES_DIR:-${COMFY_DIR}/custom_nodes}"

mkdir -p "$ROOT_DIR"/{text_encoders,vae,diffusion_models,checkpoints,audio,loras,clip_vision,ipadapter}

# ---------- logging helpers ----------
log()  { echo "[$(date +'%F %T')] $*"; }
warn() { echo "[$(date +'%F %T')] [WARN] $*" >&2; }

# Optional HF token (for gated/rate-limited repos)
HDR_AUTH=()
if [ -n "${HUGGING_FACE_HUB_TOKEN:-}" ]; then
  HDR_AUTH=(--header "Authorization: Bearer $HUGGING_FACE_HUB_TOKEN")
fi

download () {
  local url="$1" out="$2"
  local filename="$(basename "$out")"

  # If file exists and is non-empty → SKIP
  if [[ -s "$out" ]]; then
    log "SKIP (exists): $filename"
    return
  fi

  log "DOWNLOADING: $filename"
  mkdir -p "$(dirname "$out")"

  wget -S --progress=bar:force "${HDR_AUTH[@]}" \
       --tries=3 --waitretry=2 --retry-connrefused --timeout=180 \
       -O "$out" "$url"

  # Validate
  if [ ! -s "$out" ]; then
    echo "ERROR: empty or failed download: $out"
    exit 1
  fi
}

install_ipadapter_node () {
  log "Installing / refreshing ComfyUI_IPAdapter_plus custom node …"
  mkdir -p "$CUSTOM_NODES_DIR"
  cd "$CUSTOM_NODES_DIR"

  if [ -d "ComfyUI_IPAdapter_plus" ]; then
    log "  - Removing existing ComfyUI_IPAdapter_plus"
    rm -rf ComfyUI_IPAdapter_plus
  fi

  git clone --depth=1 https://github.com/cubiq/ComfyUI_IPAdapter_plus.git
  log "  - ComfyUI_IPAdapter_plus installed at $CUSTOM_NODES_DIR/ComfyUI_IPAdapter_plus"
}

echo "→ Models root:       $ROOT_DIR"
echo "→ ComfyUI root:      $COMFY_DIR"
echo "→ Trailer output:    $TRAILER_OUTPUT_DIR"
echo "→ Tools root:        $TOOLS_DIR"
echo "→ Custom nodes root: $CUSTOM_NODES_DIR"
log "Starting setup …"

# --------------------------------------
# 1. Install / refresh IPAdapter+ plugin
# --------------------------------------
install_ipadapter_node

# --------------------------------------
# 2. Core models (WAN 2.2, Juggernaut, Audio, T5, Flux2)
# --------------------------------------

# Text encoder (WAN 2.1)
download \
  "https://huggingface.co/Comfy-Org/Wan_2.1_ComfyUI_repackaged/resolve/main/split_files/text_encoders/umt5_xxl_fp8_e4m3fn_scaled.safetensors" \
  "$ROOT_DIR/text_encoders/umt5_xxl_fp8_e4m3fn_scaled.safetensors"

# VAE (WAN)
download \
  "https://huggingface.co/Comfy-Org/Wan_2.2_ComfyUI_Repackaged/resolve/main/split_files/vae/wan_2.1_vae.safetensors" \
  "$ROOT_DIR/vae/wan_2.1_vae.safetensors"

# Diffusion models (WAN 2.2 I2V 14B)
download \
  "https://huggingface.co/Comfy-Org/Wan_2.2_ComfyUI_Repackaged/resolve/main/split_files/diffusion_models/wan2.2_i2v_high_noise_14B_fp8_scaled.safetensors" \
  "$ROOT_DIR/diffusion_models/wan2.2_i2v_high_noise_14B_fp8_scaled.safetensors"

download \
  "https://huggingface.co/Comfy-Org/Wan_2.2_ComfyUI_Repackaged/resolve/main/split_files/diffusion_models/wan2.2_i2v_low_noise_14B_fp8_scaled.safetensors" \
  "$ROOT_DIR/diffusion_models/wan2.2_i2v_low_noise_14B_fp8_scaled.safetensors"

# WAN 2.2 LightX2V LoRAs
download \
  "https://huggingface.co/Comfy-Org/Wan_2.2_ComfyUI_Repackaged/resolve/main/split_files/loras/wan2.2_i2v_lightx2v_4steps_lora_v1_high_noise.safetensors" \
  "$ROOT_DIR/loras/wan2.2_i2v_lightx2v_4steps_lora_v1_high_noise.safetensors"

download \
  "https://huggingface.co/Comfy-Org/Wan_2.2_ComfyUI_Repackaged/resolve/main/split_files/loras/wan2.2_i2v_lightx2v_4steps_lora_v1_low_noise.safetensors" \
  "$ROOT_DIR/loras/wan2.2_i2v_lightx2v_4steps_lora_v1_low_noise.safetensors"

# Juggernaut XL v9
download \
  "https://huggingface.co/RunDiffusion/Juggernaut-XL-v9/resolve/a7634331b40541c153687f8b8e80bdbf2c63a0f5/JuggernautXL_v9_RunDiffusionPhoto_v2.safetensors" \
  "$ROOT_DIR/checkpoints/JuggernautXL_v9_RunDiffusionPhoto_v2.safetensors"

# Stable Audio Open 1.0
download \
  "https://huggingface.co/Comfy-Org/stable-audio-open-1.0_repackaged/resolve/main/stable-audio-open-1.0.safetensors" \
  "$ROOT_DIR/checkpoints/stable-audio-open-1.0.safetensors"

# T5-base text encoder (for Stable Audio)
download \
  "https://huggingface.co/ComfyUI-Wiki/t5-base/resolve/main/t5-base.safetensors" \
  "$ROOT_DIR/text_encoders/t5-base.safetensors"

# ---------- FLUX2 DEV MODELS ----------
# Flux2 VAE
download \
  "https://huggingface.co/Comfy-Org/flux2-dev/resolve/main/split_files/vae/flux2-vae.safetensors" \
  "$ROOT_DIR/vae/flux2-vae.safetensors"

# Flux2 diffusion model
download \
  "https://huggingface.co/Comfy-Org/flux2-dev/resolve/main/split_files/diffusion_models/flux2_dev_fp8mixed.safetensors" \
  "$ROOT_DIR/diffusion_models/flux2_dev_fp8mixed.safetensors"

# Flux2 text encoder (Mistral 3 small)
download \
  "https://huggingface.co/Comfy-Org/flux2-dev/resolve/main/split_files/text_encoders/mistral_3_small_flux2_bf16.safetensors" \
  "$ROOT_DIR/text_encoders/mistral_3_small_flux2_bf16.safetensors"

# --------------------------------------
# 3. IP-Adapter SDXL weights + CLIP Vision
# --------------------------------------

# CLIP Vision H (for vit-h IP-Adapter)
download \
  "https://huggingface.co/h94/IP-Adapter/resolve/main/models/image_encoder/model.safetensors" \
  "$ROOT_DIR/clip_vision/CLIP-ViT-H-14-laion2B-s32B-b79K.safetensors"

# Optional: CLIP Vision bigG (for vit-G variants)
download \
  "https://huggingface.co/h94/IP-Adapter/resolve/main/sdxl_models/image_encoder/model.safetensors" \
  "$ROOT_DIR/clip_vision/CLIP-ViT-bigG-14-laion2B-39B-b160k.safetensors"

# IP-Adapter SDXL Plus (general)
download \
  "https://huggingface.co/h94/IP-Adapter/resolve/main/sdxl_models/ip-adapter-plus_sdxl_vit-h.safetensors" \
  "$ROOT_DIR/ipadapter/ip-adapter-plus_sdxl_vit-h.safetensors"

# IP-Adapter SDXL Plus Face (Filmforge uses this)
download \
  "https://huggingface.co/h94/IP-Adapter/resolve/main/sdxl_models/ip-adapter-plus-face_sdxl_vit-h.safetensors" \
  "$ROOT_DIR/ipadapter/ip-adapter-plus-face_sdxl_vit-h.safetensors"

# ------------------------------------------------------------
# 4. Symlink trailer_final.mp4 into ComfyUI output/trailer_output
# ------------------------------------------------------------
log "Ensuring trailer symlink exists"

mkdir -p "$TRAILER_OUTPUT_DIR"
mkdir -p "${COMFY_DIR}/output/trailer_output"

TRAILER_SRC="${TRAILER_OUTPUT_DIR}/trailer_final.mp4"
TRAILER_DEST="${COMFY_DIR}/output/trailer_output/trailer_final.mp4"

ln -sf "$TRAILER_SRC" "$TRAILER_DEST"
echo "Symlink: $TRAILER_DEST → $TRAILER_SRC"

# ------------------------------------------------------------
# 5. Symlink input/characters → ../output
# ------------------------------------------------------------
log "Setting up characters symlink"

cd "$COMFY_DIR"
mkdir -p input
cd input

if [[ -e "characters" && ! -L "characters" ]]; then
  warn "input/characters exists and is not a symlink – renaming to characters.bak"
  mv characters "characters.bak.$(date +%s)"
fi

if [[ -L "characters" ]]; then
  rm -f characters
fi

ln -s ../output characters
echo "Symlink: ${COMFY_DIR}/input/characters → ../output"

# ------------------------------------------------------------
# 6. Symlink input/flux_krea → ../output/flux_krea
# ------------------------------------------------------------
log "Setting up flux_krea symlink"

cd "$COMFY_DIR/input"

if [[ -e "flux_krea" && ! -L "flux_krea" ]]; then
  warn "input/flux_krea exists and is not a symlink – renaming to flux_krea.bak"
  mv flux_krea "flux_krea.bak.$(date +%s)"
fi

if [[ -L "flux_krea" ]]; then
  rm -f flux_krea
fi

ln -s ../output/flux_krea flux_krea
echo "Symlink: ${COMFY_DIR}/input/flux_krea → ../output/flux_krea"

# ------------------------------------------------------------
# 7. Copy filmforge_stitch custom node
# ------------------------------------------------------------
log "Installing FilmforgeStitch custom node (if present)"

FILMFORGE_STITCH_SRC="${TOOLS_DIR}/filmforge_stitch"

if [[ -d "$FILMFORGE_STITCH_SRC" ]]; then
  mkdir -p "$CUSTOM_NODES_DIR"
  if [[ -d "${CUSTOM_NODES_DIR}/filmforge_stitch" ]]; then
    rm -rf "${CUSTOM_NODES_DIR}/filmforge_stitch"
  fi
  cp -r "$FILMFORGE_STITCH_SRC" "$CUSTOM_NODES_DIR/"
  echo "Copied filmforge_stitch → ${CUSTOM_NODES_DIR}/filmforge_stitch"
else
  warn "No filmforge_stitch directory at ${FILMFORGE_STITCH_SRC} – skipping custom node install"
fi

# ------------------------------------------------------------
# 8. Restart ComfyUI (supervisor if available, else python main.py)
# ------------------------------------------------------------
log "Restarting ComfyUI on port 8188"

SUPERVISOR_SCRIPT="/opt/supervisor-scripts/comfyui.sh"
USE_SUPERVISOR=false

if command -v supervisorctl >/dev/null 2>&1 && [[ -f "$SUPERVISOR_SCRIPT" ]]; then
  USE_SUPERVISOR=true
fi

if [[ "$USE_SUPERVISOR" == true ]]; then
  log "Supervisor detected – updating comfyui.sh to port 8188 (if needed)"

  if ! grep -q -- "--port 8188" "$SUPERVISOR_SCRIPT"; then
    sed -i -E 's/--port[[:space:]]+[0-9]+/--port 8188/g' "$SUPERVISOR_SCRIPT" || \
      warn "Failed to edit $SUPERVISOR_SCRIPT with sed"
  fi

  log "Restarting comfyui via supervisorctl"
  supervisorctl restart comfyui || warn "supervisorctl restart comfyui failed"

else
  log "Supervisor not found – restarting ComfyUI by pkill + python main.py"

  pkill -f "python main.py" 2>/dev/null || true

  cd "$COMFY_DIR"
  nohup python main.py --listen 0.0.0.0 --port 8188 \
    > /workspace/comfyui.log 2>&1 &

  echo "ComfyUI started via python main.py (log: /workspace/comfyui.log)"
fi

# ------------------------------------------------------------
# 9. Final info
# ------------------------------------------------------------
log "Setup complete"
echo "Models:"
find "$ROOT_DIR" -type f -name "*.safetensors" -print | sed 's/^/  /' || true
echo
echo "Custom nodes in ${CUSTOM_NODES_DIR}:"
ls -1 "$CUSTOM_NODES_DIR" || true

END_TS=$(date +%s)
ELAPSED=$((END_TS - START_TS))
hrs=$((ELAPSED / 3600))
mins=$(((ELAPSED % 3600) / 60))
secs=$((ELAPSED % 60))
printf "[%s] Total setup time: %02d:%02d:%02d (h:m:s)\n" "$(date +'%F %T')" "$hrs" "$mins" "$secs"
