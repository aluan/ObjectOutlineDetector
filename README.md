# ObjectOutlineDetector

真实 iOS SwiftUI 项目：拍照后 Core ML 实例分割 + 识别模型支持的所有 COCO 物体 + 贴边描边动画叠加。

> 默认使用 `yolov8s-seg` COCO 分割模型。它能识别并分割 COCO 支持的所有类别，不再只限制 apple/cup/plate。

## 运行

1. 准备模型：

```bash
cd /Users/aluan/ObjectOutlineDetector
bash Scripts/prepare_model.sh
```

2. 打开项目：

```bash
open ObjectOutlineDetector.xcodeproj
```

3. 用真机运行。

相机和 Core ML 实时推理必须用真机体验；模拟器没有真实摄像头。

## 文件结构

```text
ObjectOutlineDetector.xcodeproj
ObjectOutlineDetector/
  ObjectOutlineDetectorApp.swift
  ContentView.swift
  CameraManager.swift
  CameraPreview.swift
  DetectionOverlayView.swift
  Detector.swift
  YOLOPostProcessor.swift
  Info.plist
Scripts/
  prepare_model.sh
```

## 替换成自定义模型

把导出的 `YOLO.mlpackage` 放到：

```text
/Users/aluan/ObjectOutlineDetector/ObjectOutlineDetector/YOLO.mlpackage
```

如果你的模型类别名包含 `plate`，`Detector.swift` 里的过滤集合已经支持。

## 导出报错排查

如果看到：

```text
only 0-dimensional arrays can be converted to Python scalars
```

通常是 Python 3.13 / torch / coremltools 组合兼容问题。当前 `Scripts/prepare_model.sh` 已改为强制创建 `.venv-coreml` 并优先使用 Python 3.11，同时固定 `coremltools==8.3.0`、`ultralytics==8.3.40`，并优先导出更稳定的 `yolov8n.pt`。

如果之前已经有失败的 `.venv`，可以忽略；新脚本使用的是 `.venv-coreml`。
