# 开源与模型声明（第三方组件）

Virtual 尊重开源社区。本页列出客户端涉及的主要第三方组件与模型及其许可。

## 内置可选模型：MiniCPM5-2B heretic（Q6_K）

- **文件**：`MiniCPM5-2B-heretic-Q6_K.gguf`（2,070,225,632 字节，
  SHA-256 `1FF2BC11…7AE4A`；不随安装包分发，首次使用时从本站
  `/models/` 目录联网下载，下载后校验完整性）
- **许可证**：Apache License 2.0（下称 Apache-2.0）
- **著作权与来源（模型链）**：
  - 基座模型：[openbmb/MiniCPM5-2B](https://huggingface.co/openbmb/MiniCPM5-2B)（OpenBMB，Apache-2.0，2.5B 参数，131K 上下文）
  - 角色扮演向微调（heretic / 解除拒答）：[Dingdust/MiniCPM5-2B-heretic](https://huggingface.co/Dingdust/MiniCPM5-2B-heretic)（Apache-2.0）
  - 量化（GGUF / llama.cpp 格式）：[mradermacher/MiniCPM5-2B-heretic-GGUF](https://huggingface.co/mradermacher/MiniCPM5-2B-heretic-GGUF)（Apache-2.0）

依据 Apache-2.0 第 4 条（再分发条件），我们随本声明：

1. 保留并指明上述原作者的著作权与来源链接；
2. 附上许可获取方式：Apache-2.0 全文见 <https://www.apache.org/licenses/LICENSE-2.0>；
3. 说明本分发形式为「原量化文件原样托管分发，未作修改」。

模型下载与推理均在你的设备上完成，不经任何第三方中转。
模型输出由 AI 生成，属虚构演绎，不代表原作者立场。

## 本地推理引擎

- **llama.cpp**（MIT 许可）：本地推理由 llama.cpp 执行；Virtual 客户端经 **nobodywho**（Dart/Rust 封装库）调用其 GGUF 运行时。

## 修改与反馈

若你对本声明内容有疑问或补正，请通过官网公开渠道反馈。
