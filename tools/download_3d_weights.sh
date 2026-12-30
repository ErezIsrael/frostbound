#!/usr/bin/env bash
# One-time setup: download TRELLIS2/Pixal3D image-to-3D weights into ComfyUI.
# Resume-safe (wget -c). Log: ~/trellis_download.log
set -u
M="${COMFY_MODELS:-$HOME/ComfyUI/models}"

dl() {  # dl <dest-relative-path> <url>
  local dest="$M/$1" url="$2"
  mkdir -p "$(dirname "$dest")"
  echo "=== $(date +%H:%M:%S) $1 ==="
  if wget -c -q --show-progress --progress=dot:giga -O "$dest" "$url"; then
    echo "OK   $1 ($(du -h "$dest" | cut -f1))"
  else
    echo "FAIL $1"
  fi
}

dl vae/trellis_2_texture_vae_bf16.safetensors \
   "https://huggingface.co/Comfy-Org/Pixal3D/resolve/main/vae/trellis_2_texture_vae_bf16.safetensors"
dl vae/trellis_2_shape_vae_bf16.safetensors \
   "https://huggingface.co/Comfy-Org/Pixal3D/resolve/main/vae/trellis_2_shape_vae_bf16.safetensors"
dl clip_vision/dino_v3_L_naf_fp32.safetensors \
   "https://huggingface.co/Comfy-Org/Pixal3D/resolve/main/clip_vision/dino_v3_L_naf_fp32.safetensors"
dl geometry_estimation/moge_2_vitl_normal_fp16.safetensors \
   "https://huggingface.co/Comfy-Org/MoGe/resolve/main/geometry_estimation/moge_2_vitl_normal_fp16.safetensors"
dl background_removal/birefnet.safetensors \
   "https://huggingface.co/Comfy-Org/BiRefNet/resolve/main/background_removal/birefnet.safetensors"
dl diffusion_models/trellis_2_int8_convrot.safetensors \
   "https://huggingface.co/Comfy-Org/TRELLIS.2/resolve/main/diffusion_models/trellis_2_int8_convrot.safetensors"

echo "=== $(date +%H:%M:%S) all downloads attempted ==="