FROM runpod/comfy:latest   # or nvidia/cuda + manual comfy install
WORKDIR /workspace/ComfyUI

# Copy our tools + custom node
COPY tools/ tools/

# OPTIONAL: run filmforge_setup here so image is “pre-warmed”
RUN bash tools/filmforge_setup.sh /workspace/ComfyUI/models || true

COPY start.sh /start.sh
ENTRYPOINT ["/start.sh"]