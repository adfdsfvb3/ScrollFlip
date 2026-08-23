# ScrollFlip ⇅

macOS 的「自然滚动」对触控板很符合直觉，但打开之后鼠标滚轮的方向就反了。
ScrollFlip 是一个常驻菜单栏的小工具：**触控板保持自然滚动，鼠标滚轮方向自动反转**，两全其美。

## 原理

macOS 的滚动事件里，触控板 / Magic Mouse 产生的是连续滚动（`scrollWheelEventIsContinuous == 1`），传统鼠标滚轮产生的是离散滚动（`== 0`）。ScrollFlip 用 `CGEventTap` 拦截滚动事件，只反转离散滚动的垂直方向，触控板完全不受影响。

## 使用

1. 下载 [Releases](../../releases) 里的 `ScrollFlip.app.zip`，解压后把 `ScrollFlip.app` 拖进「应用程序」
2. 因为 App 没有付费开发者签名，首次打开请**右键 → 打开**
3. 首次运行会提示需要「输入监控」权限：系统设置 → 隐私与安全性 → 输入监控，打开 ScrollFlip 的开关，授权后自动生效，无需重启
4. 在系统设置里打开「触控板 → 滚动缩放 → 自然滚动」
5. 菜单栏出现 **⇅** 图标即生效

菜单栏图标功能：

- **反转鼠标滚轮**：临时开关
- **开机自启**：登录后自动运行
- **权限设置…**：一键跳转到输入监控设置页

## 从源码构建

需要 macOS 13+ 和 Xcode 命令行工具：

```bash
./build.sh
open ScrollFlip.app
```

## 要求

- macOS 13 (Ventura) 及以上
- Apple Silicon（Intel 可自行用源码构建）
