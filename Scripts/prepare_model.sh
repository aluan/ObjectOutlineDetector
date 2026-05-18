#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="$ROOT/ObjectOutlineDetector"
MODEL_PACKAGE_OUT="$APP_DIR/YOLO.mlpackage"
MODEL_MODEL_OUT="$APP_DIR/YOLO.mlmodel"
VENV="$ROOT/.venv-coreml"

if [[ -d "$MODEL_PACKAGE_OUT" || -f "$MODEL_MODEL_OUT" ]]; then
  echo "Model already exists:"
  [[ -d "$MODEL_PACKAGE_OUT" ]] && echo "  $MODEL_PACKAGE_OUT"
  [[ -f "$MODEL_MODEL_OUT" ]] && echo "  $MODEL_MODEL_OUT"
  echo "Remove it first if you want to re-export."
  exit 0
fi

pick_python() {
  for candidate in \
    /opt/homebrew/bin/python3.11 \
    /usr/local/bin/python3.11 \
    /Library/Frameworks/Python.framework/Versions/3.11/bin/python3 \
    python3.11
  do
    if command -v "$candidate" >/dev/null 2>&1; then
      "$candidate" - <<'PY' >/dev/null 2>&1 && { echo "$candidate"; return 0; }
import sys
raise SystemExit(0 if sys.version_info[:2] == (3, 11) else 1)
PY
    fi
  done
  return 1
}

PYTHON_BIN="$(pick_python || true)"
if [[ -z "${PYTHON_BIN}" ]]; then
  echo "ERROR: coremltools/Ultralytics 导出建议使用 Python 3.11。请先安装 python@3.11。" >&2
  echo "例如：brew install python@3.11" >&2
  exit 1
fi

echo "Using Python: $PYTHON_BIN"
rm -rf "$VENV"
"$PYTHON_BIN" -m venv "$VENV"
source "$VENV/bin/activate"
python -m pip install --upgrade pip setuptools wheel
# 固定到相对稳定的转换组合，避开 Python 3.13 + torch/coremltools 新版本兼容坑。
python -m pip install \
  "numpy<2.0" \
  "protobuf<5" \
  "coremltools==8.3.0" \
  "ultralytics==8.3.40"

python - <<'PY'
from pathlib import Path
import shutil
from ultralytics import YOLO

root = Path('/Users/aluan/ObjectOutlineDetector')
app_dir = root / 'ObjectOutlineDetector'

# 使用 YOLO segmentation 模型，输出 box + mask，支持拍照后贴边描边。
model_names = ['yolov8s-seg.pt']
last_error = None

for model_name in model_names:
    try:
        print(f'Exporting {model_name} to Core ML...')
        model = YOLO(model_name)
        result = model.export(format='coreml', imgsz=640, nms=False, half=False, int8=False)
        result_path = Path(result)
        package_out = app_dir / 'YOLO.mlpackage'
        model_out = app_dir / 'YOLO.mlmodel'
        if package_out.exists():
            shutil.rmtree(package_out)
        if model_out.exists():
            model_out.unlink()
        if result_path.is_dir():
            shutil.copytree(result_path, package_out)
            print(f'Exported model to {package_out}')
        else:
            shutil.copy2(result_path, model_out)
            print(f'Exported model to {model_out}')
        raise SystemExit(0)
    except Exception as exc:
        last_error = exc
        print(f'Failed exporting {model_name}: {exc}')

raise SystemExit(f'All Core ML exports failed. Last error: {last_error}')
PY
