# ChatterVoice (`ChatterVoice.app`)

配合 `projects/Chatter`（`v1.2.0+`）使用的 **macOS 原生菜单栏离线语音输入小应用**。
采用 **按住 `R3` 说话、松手自动粘贴上屏（Push-to-Talk）** 模式，直接调用 Apple Silicon 本机离线语音识别引擎（`Speech.framework` + `AVAudioEngine`）并内置魔兽世界热词纠错表，**无需开启或配置 macOS 系统听写、无需设置系统快捷键、无需开终端窗口**。

## 1. 使用方式（首次仅需点一次权限）

1. 双击打开 `/Applications/ChatterVoice.app`（构建安装命令：`./tools/ChatterVoice/build_app.sh --install --open`）。
2. 首次启动在系统弹窗中点击允许 **麦克风**、**语音识别** 与 **辅助功能**（可在右上角菜单栏 `🎤` 图标中随时查看 `🔐 权限` 状态，并可一键勾选 **「开机自动后台启动」**）。
3. 进入《魔兽世界：无限》，在非战斗状态下：
   - **按住右摇杆 `R3` 说话**：左下角 Chatter 聊天窗口原位自动展开贴合输入栏，同时浮出半透明实时识别字幕胶囊（按住期间若想放弃可随时按 **`B`** 取消录音）；
   - **松开 `R3`**：文字经魔兽热词纠错后自动粘贴进 Chatter 聊天框输入栏（并自动还原你原本的剪贴板内容）；
   - **按 `A` 发送** / **按 `LB`、`RB` 切频道** / **按 `Y` 清空（或直接再次按住 `R3` 覆盖重说）** / **按 `B` 清空关闭**。

## 2. 自定义魔兽热词与谐音纠错

点击右上角菜单栏 `🎤` 图标 → **「编辑魔兽热词与纠错词表 (hotwords.json)…」**，即可直接编辑：

```text
~/Library/Application Support/ChatterVoice/hotwords.json
```

保存后下一次按住 `R3` 说话立即自动生效，无需重启应用。

## 3. 重新编译与安装

```bash
./tools/ChatterVoice/build_app.sh --install --open
```
