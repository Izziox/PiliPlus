<div align="center">
    <img width="200" height="200" src="assets/images/logo/logo.png">
</div>



<div align="center">
    <h1>PiliPlus</h1>
<div align="center">

中文 | [English](README.en.md)

![GitHub repo size](https://img.shields.io/github/repo-size/bggRGjQaUbCoE/PiliPlus) 
![GitHub Repo stars](https://img.shields.io/github/stars/bggRGjQaUbCoE/PiliPlus) 
![GitHub all releases](https://img.shields.io/github/downloads/bggRGjQaUbCoE/PiliPlus/total) 
</div>
    <p>使用Flutter开发的BiliBili第三方客户端</p>
    
<img src="assets/screenshots/510shots_so.png" width="32%" alt="home" />
<img src="assets/screenshots/174shots_so.png" width="32%" alt="home" />
<img src="assets/screenshots/850shots_so.png" width="32%" alt="home" />
<br/>
<img src="assets/screenshots/main_screen.png" width="96%" alt="home" />
<br/>
</div>


<br/>

## 与主分支的区别

本分支 `linux-arm64-support` 在保持上游（[bggRGjQaUbCoE/PiliPlus](https://github.com/bggRGjQaUbCoE/PiliPlus)）功能同步的基础上，额外提供：

- **Linux ARM64 支持**：本机与 GitHub Actions 共用社区版 Flutter 构建脚本，提供 DEB、tar.gz 和 SHA-256 校验文件。
- **字体显示**：内置 Noto Sans CJK SC、Noto Sans、Noto Sans Math 和 Noto Color Emoji，弹幕也使用这些字体回退。
- **直播弹幕**：支持文字中的图片表情和整条表情，图片加载失败时保留文字。
- **桌面交互**：保留首页刷新开关、白色悬浮按钮及 GTK 客户端标题栏的最小化、最大化和关闭按钮。
- **播放**：Linux 默认优先 AVC 和 HEVC，在检测到高通 MSM VA-API 驱动时优先使用 `vaapi-copy`。播放信息中显示实际解码方式，用户设置优先。

> 其余功能与上游主分支保持一致，并定期同步上游最新代码。

## 适配平台

- [x] Android
- [x] iOS
- [x] Pad
- [x] Windows
- [x] Linux

[![Packaging status](https://repology.org/badge/vertical-allrepos/piliplus.svg)](https://repology.org/project/piliplus/versions)

## refactor

- [ ] gRPC [wip]
- [x] 用户界面
- [x] 其他

## feat

- [x] 编辑动态
- [x] DLNA 投屏
- [x] 离线缓存/播放
- [x] 移动端支持点击弹幕悬停，点赞、复制、举报 by [@My-Responsitories](https://github.com/My-Responsitories)
- [x] 播放音频
- [x] 跳过番剧片头/片尾
- [x] 安卓端 `loudnorm` 适配 by [@My-Responsitories](https://github.com/My-Responsitories)
- [x] Win/Mac 支持极验、短信登录 by [@My-Responsitories](https://github.com/My-Responsitories)
- [x] 视频截取动图 by [@My-Responsitories](https://github.com/My-Responsitories)
- [x] AI 原声翻译
- [x] SuperChat
- [x] 播放课堂视频
- [x] 发起投票
- [x] 发布动态/评论支持`富文本编辑`/`表情显示`/`@用户`
- [x] 修改消息设置
- [x] 修改聊天设置
- [x] 展示折叠消息
- [x] 查看用户图文
- [x] 动态话题
- [x] 直播分区
- [x] 分享`视频`/`番剧`/`动态`/`专栏`/`直播`至消息
- [x] 创建/修改/删除关注分组
- [x] 移除粉丝
- [x] 直播弹幕发送表情
- [x] 收藏夹排序
- [x] 稍后再看 ~~`未看`~~ / `未看完` / ~~`已看完`~~ 分类
- [x] WebDAV 备份/恢复设置
- [x] 保存评论/动态
- [x] 高级弹幕 by [@My-Responsitories](https://github.com/My-Responsitories)
- [x] 取消/置顶评论
- [x] 记笔记
- [x] 多账号支持 by [@My-Responsitories](https://github.com/My-Responsitories)
- [x] 屏蔽带货动态/评论
- [x] 互动视频
- [x] 发评/动态反诈
- [x] 高能进度条
- [x] 滑动跳转预览视频缩略图
- [x] Live Photo
- [x] 复制/移动/排序收藏夹/稍后再看视频
- [x] 超分辨率
- [x] 合并弹幕
- [x] 会员彩色弹幕
- [x] 播放全部/继续播放/倒序播放
- [x] Cookie登录
- [x] 显示视频分段信息
- [x] 调节字幕大小
- [x] 调节全屏弹幕大小
- [x] 收藏夹/稍后再看多选删除
- [x] 搜索用户动态
- [x] 直播弹幕
- [x] 修改头像/用户名/签名/性别/生日
- [x] 创建/编辑/删除收藏夹
- [x] 评论楼中楼查看对话
- [x] 评论楼中楼定位点击查看的评论
- [x] 评论楼中楼按热度/时间排序
- [x] 评论点踩
- [x] 私信发图
- [x] 投币动画
- [x] 取消/追番，更新追番状态
- [x] 取消/订阅合集
- [x] SponsorBlock
- [x] 显示视频完整合集
- [x] 三连动画
- [x] 番剧三连
- [x] 带图评论
- [x] 视频TAG
- [x] 筛选搜索
- [x] 转发动态
- [x] 合集图片
- [x] 删除/置顶/撤回私信
- [x] 举报用户/评论/视频/动态
- [x] 删除/发布/置顶文本/图片动态
- [x] 其他

## opt

- [x] 专栏界面
- [x] 私信界面
- [x] 收藏面板
- [x] PIP
- [x] 视频封面
- [x] 回复界面
- [x] 系统通知
- [x] 评论显示
- [x] 亮度调节
- [x] 视频播放
- [x] 视频staff
- [x] 防止bottomsheet遮挡全屏视频
- [x] 其他

## fix

- [x] 番剧分集点赞/投币/收藏
- [x] bugs

<br/>

## 功能

- [x] 推荐视频列表(app端)
- [x] 最热视频列表
- [x] 热门直播
- [x] 番剧列表
- [x] 屏蔽黑名单内用户视频
- [x] 无痕模式（播放视为未登录）
- [x] 游客模式（推荐视为未登录）

- [x] 用户相关
  - [x] 粉丝、关注用户、拉黑用户查看
  - [x] 用户主页查看
  - [x] 关注/取关用户
  - [x] 离线缓存
  - [x] 稍后再看
  - [x] 观看记录
  - [x] 我的收藏
  - [x] 站内私信
  
- [x] 动态相关
  - [x] 全部、投稿、番剧分类查看
  - [x] 动态评论查看
  - [x] 动态评论回复功能

- [x] 视频播放相关
  - [x] 双击快进/快退
  - [x] 双击播放/暂停
  - [x] 垂直方向调节亮度/音量
  - [x] 垂直方向上滑全屏、下滑退出全屏
  - [x] 水平方向手势快进/快退
  - [x] 全屏方向设置
  - [x] 倍速选择/长按2倍速
  - [x] 硬件加速（视机型而定）
  - [x] 画质选择（高清画质未解锁）
  - [x] 音质选择（视视频而定）
  - [x] 解码格式选择（视视频而定）
  - [x] 弹幕
  - [x] 字幕
  - [x] 记忆播放
  - [x] 视频比例：高度/宽度适应、填充、包含等
     
- [x] 搜索相关
  - [x] 热搜
  - [x] 搜索历史
  - [x] 默认搜索词
  - [x] 投稿、番剧、直播间、用户搜索
  - [x] 视频搜索排序、按时长筛选
    
- [x] 视频详情页相关
  - [x] 视频选集(分p)切换
  - [x] 点赞、投币、收藏/取消收藏
  - [x] 相关视频查看
  - [x] 评论用户身份标识
  - [x] 评论(排序)查看、二楼评论查看
  - [x] 主楼、二楼评论回复功能
  - [x] 评论点赞
  - [x] 评论笔记图片查看、保存

- [x] 设置相关
  - [x] 画质、音质、解码方式预设      
  - [x] 图片质量设定
  - [x] 主题模式：亮色/暗色/跟随系统
  - [x] 震动反馈(可选)
  - [x] 高帧率
  - [x] 自动全屏
  - [x] 横屏适配
- [ ] 等等

<br/>

## Linux ARM64 云端构建

推送到 `linux-arm64-support` 或 `main` 后，GitHub Actions 会在 Ubuntu 26.04 ARM64 上使用社区版 Flutter 原生编译。也可以打开 [Build for Linux arm64](https://github.com/Izziox/PiliPlus/actions/workflows/linux_arm64.yml)，点击 **Run workflow** 单独构建。多平台工作流 **Build** 中的 **Build Linux-arm64** 调用同一流程。

构建前会运行 Linux 偏好设置和直播弹幕测试。构建后会核对版本、架构、校验值和两种包的内容。通过后，在该次运行的 **Artifacts** 下可分别下载 `.deb`、`.tar.gz` 和 `.sha256`，将三个文件放在同一目录即可按下文校验。

普通推送或留空 `tag` 时只上传构建产物。手动运行时填写 `tag` 才会将这三个文件发布到[对应的 GitHub Release](https://github.com/Izziox/PiliPlus/releases)。

## Linux ARM64 原生构建

在 Ubuntu 26.04 ARM64 上，从仓库根目录执行以下命令。先检查 apt 的安装计划，设备专用的 Mesa 或系统库不应为构建被替换。

```bash
xargs -a tool/linux_arm64_packages.txt sudo apt-get install --no-install-recommends
bash tool/build_linux_arm64.sh --with-tests
```

脚本会下载并校验 [Flutter-SDK-ARM64 社区包](https://github.com/zhzhzhy/Flutter-SDK-ARM64/releases/tag/Flutter-SDK-2026-11-06) 和 PowerShell，补齐社区包浅克隆缺少的 Git 版本信息。首次运行时，Flutter 会按引擎版本获取对应的 ARM64 Dart、引擎和构建工具。网络受限时可在运行前设置 `FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn`。

工具链默认位于 `~/.cache/piliplus-linux-arm64`，可用 `PILIPLUS_ARM64_TOOLS` 指向另一个专用目录。`patch.ps1` 会重置该目录里的 Flutter 源码并修改专用 Pub 缓存，请勿放入日常开发用的 SDK。其他平台通过 `.fvmrc` 选择上游稳定版。

Linux 使用 `media_kit_video` 的 `d01a1ed` 版本。启用硬件加速后，插件通过 GDK 获取 EGL 显示连接，在 Flutter 渲染线程上使用 GPU 输出原分辨率画面。可在终端查看 `H/W rendering` 及显卡名称。播放信息中的 `vaapi-copy` 只代表解码方式。

构建时，GNU patch 只在构建目录内应用 [Linux 渲染补丁](linux/media_kit_video.patch)。关闭播放器时，插件等待当前帧渲染完成，再释放纹理和 EGL 上下文。软件渲染回退路径合并待处理的刷新请求，避免 GTK 主线程等待显示时间，并在缩放前处理旋转标记。更新插件时，请在 Wayland 和 X11 下复测横竖屏切换、带旋转标记的视频和连续进出播放器。检查帧率时同时观察 Flutter 纹理更新间隔，单看解码丢帧数可能漏掉卡顿。

构建产物在 `dist/`。在该目录中执行 `sha256sum -c PiliPlus_linux_<版本>_arm64.sha256` 校验，然后用 `sudo apt install ./PiliPlus_linux_<版本>_arm64.deb` 安装，或解压 `.tar.gz` 后运行其中的 `./piliplus`。请将 `<版本>` 替换成实际版本号。

## 下载

Linux ARM64 请使用本分支的 [Actions 构建产物](https://github.com/Izziox/PiliPlus/actions/workflows/linux_arm64.yml) 或 [Releases](https://github.com/Izziox/PiliPlus/releases)。其他平台可从[上游 Releases](https://github.com/bggRGjQaUbCoE/PiliPlus/releases) 下载。

<br/>

## 声明

此项目（PiliPlus）是个人为了兴趣而开发，仅用于学习和测试，请于下载后24小时内删除。
所用API皆从官方网站收集，不提供任何破解内容。
在此致敬原作者：[guozhigq/pilipala](https://github.com/guozhigq/pilipala)
在此致敬上游作者：[orz12/PiliPalaX](https://github.com/orz12/PiliPalaX)
本仓库做了更激进的修改，感谢原作者的开源精神。

感谢使用


<br/>

## 致谢

- [bilibili-API-collect](https://github.com/SocialSisterYi/bilibili-API-collect)
- [flutter_meedu_videoplayer](https://github.com/zezo357/flutter_meedu_videoplayer)
- [media-kit](https://github.com/media-kit/media-kit)
- [dio](https://pub.dev/packages/dio)
- 等等

<br/>
<br/>
<br/>

## Star History

<a href="https://star-history.dera.page/#bggRGjQaUbCoE/PiliPlus&Date">
 <picture>
   <source media="(prefers-color-scheme: dark)" srcset="https://star-history.dera.page/svg?repos=bggRGjQaUbCoE/PiliPlus&type=Date&theme=dark" />
   <source media="(prefers-color-scheme: light)" srcset="https://star-history.dera.page/svg?repos=bggRGjQaUbCoE/PiliPlus&type=Date" />
   <img alt="Star History Chart" src="https://star-history.dera.page/svg?repos=bggRGjQaUbCoE/PiliPlus&type=Date" />
 </picture>
</a>
