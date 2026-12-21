# 整餐前景分割权重

本目录随项目保存 U²-Net-p ONNX，后台启动后首次使用时加载一次，以 CPU 推理；不会在用户识别期间自动下载模型，也不需要 API Key。

- 研究与模型来源：[U²-Net](https://github.com/xuebinqin/U-2-Net)，Qin et al., Pattern Recognition 106 (2020), 107404。
- 上游 ONNX 发布：[rembg 模型](https://github.com/danielgatis/rembg/releases/download/v0.0.0/u2netp.onnx)。
- 本次下载镜像：[edgetools/u2netp](https://huggingface.co/edgetools/u2netp)，通过 hf-mirror.com 下载后核对一致性。
- 文件大小：4,574,861 字节。
- SHA-256：309c8469258dda742793dce0ebea8e6dd393174f89934733ecc8b14c76f4ddd8。
- 模型许可：Apache-2.0，见 LICENSE-U2NET.txt。
- 输入归一化与输出约定参考 [rembg U2netpSession](https://github.com/danielgatis/rembg/blob/main/rembg/sessions/u2netp.py) 和 [BaseSession](https://github.com/danielgatis/rembg/blob/main/rembg/sessions/base.py)。本项目自写推理适配器，不依赖 rembg 包。

结果用于装饰贴纸，不用于推断营养或测量重量。缺少权重或分割异常时退回原照片。
