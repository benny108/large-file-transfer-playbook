# 大文件传输与修复实战方案

这是一个面向科研数据集、大模型权重、医学影像压缩包等**多 GB 大文件**的传输方案仓库。

它解决的核心问题是：

> 文件传完了、大小也一样，但里面可能已经坏了。

所以本方案不只讲“怎么传”，更强调：

- 怎么监控大文件传输；
- 怎么发现静默损坏；
- 怎么验证 ZIP 内部文件完整性；
- 怎么只补传坏掉的少数文件，而不是重传整个大包；
- 什么时候应该改用 `rsync` / SFTP / 私有 relay。

## 教学教程

如果你想教学生怎么传大数据，可以直接看：

```text
docs/large-data-transfer-tutorial.zh-CN.md
```

链接：[大数据传输教学指南](docs/large-data-transfer-tutorial.zh-CN.md)

## 一句话结论

大文件传输不要只看文件大小，必须做：

```bash
sha256sum dataset.zip
unzip -tq dataset.zip
```

如果 `unzip -tq` 报 `bad CRC`，说明 ZIP 里面有文件损坏，即使总大小完全一致也不能直接用。

## 适用场景

适合这些情况：

- Windows / macOS / Linux 之间传多 GB 数据集；
- 本地电脑和远程服务器不在同一个局域网；
- P2P 工具速度快但容易中途断；
- ZIP 文件大小对了，但解压时发现少量图片或文件坏了；
- 不想重新传整个 5GB、10GB、100GB 文件，只想补坏掉的部分。

## 总流程

```text
发送大文件
  ↓
接收端保存日志
  ↓
检查文件大小和 SHA256
  ↓
运行 unzip -tq 做内部完整性校验
  ↓
如果没有错误：可以使用
  ↓
如果只有少量 bad CRC：生成坏文件列表
  ↓
源机器提取这些坏文件，打 patch zip
  ↓
接收端删除坏条目并重新加入正确条目
  ↓
再次 unzip -tq，直到无错误
```

## 推荐决策树

```text
只是想快速传一次？
  ├─ 可以先用 p2pf / croc
  ├─ 传完立刻 sha256 + unzip -t
  └─ 如果坏了，优先只补坏文件

网络不稳定，或者文件特别大？
  ├─ 优先 rsync -avP --append-verify
  ├─ 或者 WinSCP / SFTP 选择 Resume / Continue
  └─ 不建议长期依赖不能断点续传的工具

两台机器都在公网/跨网络？
  ├─ 如果服务器可 SSH，优先 rsync / SFTP
  ├─ 如果必须用 croc，建议自建 relay
  └─ 对超大文件，不要完全信任浏览器/WebSocket 长连接
```

## 方式 A：在 Linux 服务器上用 p2pf 接收

发送端启动后，接收端运行：

```bash
mkdir -p /data/incoming
cd /data/incoming
nohup /opt/p2pf/p2pf get <PAIR_CODE> > p2pf-<PAIR_CODE>.log 2>&1 < /dev/null &
echo $! > p2pf-<PAIR_CODE>.pid
```

查看进度：

```bash
cd /data/incoming
pid=$(cat p2pf-<PAIR_CODE>.pid)
ps -p "$pid" -o pid=,etime=,stat=,cmd=
tr '\r' '\n' < p2pf-<PAIR_CODE>.log | tail -n 20
stat -c 'bytes=%s' dataset.zip
```

也可以直接用仓库脚本：

```bash
bash scripts/p2pf_receive.sh <PAIR_CODE> /data/incoming /opt/p2pf/p2pf
```

持续监控：

```bash
bash scripts/monitor_p2pf.sh \
  /data/incoming/p2pf-<PAIR_CODE>.pid \
  /data/incoming/p2pf-<PAIR_CODE>.log \
  /data/incoming/dataset.zip
```

## 方式 B：校验 ZIP 是否真的完整

运行：

```bash
bash scripts/check_zip.sh /data/incoming/dataset.zip
```

它会输出类似：

```text
zip=/data/incoming/dataset.zip
bytes=6838152513
sha256=xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
unzip_exit=0
bad_crc_count=0
mismatch_count=0
```

如果是这样，说明 ZIP 可以用。

它还会生成：

```text
dataset.zip.test.log
dataset.zip.bad_crc_files.txt
```

如果出现：

```text
bad_crc_count=50
```

说明里面有 50 个文件 CRC 错误。

## 方式 C：只补传坏文件，不重传整个 ZIP

如果只有少量文件坏了，没必要重传整个大包。

### 第一步：接收端生成坏文件列表

```bash
bash scripts/check_zip.sh /data/incoming/dataset.zip
```

得到：

```text
/data/incoming/dataset.zip.bad_crc_files.txt
```

把这个列表发回源机器。

### 第二步：Windows 源机器生成 patch zip

如果源机器上原始 ZIP 是好的，并且装了 7-Zip，可以运行：

```powershell
powershell -ExecutionPolicy Bypass -File scripts/New-ZipPatchFromBadList.ps1 `
  -SourceZip "D:\dataset.zip" `
  -BadList "D:\bad_crc_files.txt" `
  -OutputZip "D:\dataset_patch.zip" `
  -StripPrefix "dataset/"
```

生成后记录：

```powershell
Get-FileHash D:\dataset_patch.zip -Algorithm SHA256
```

### 第三步：传 patch zip

patch zip 通常很小，可以继续用 p2pf / croc / scp / SFTP 传。

传完后先校验 patch：

```bash
sha256sum /data/incoming/dataset_patch.zip
unzip -tq /data/incoming/dataset_patch.zip
```

### 第四步：接收端修复原 ZIP

```bash
bash scripts/repair_zip_from_patch.sh \
  /data/incoming/dataset.zip \
  /data/incoming/dataset_patch.zip \
  /data/incoming/dataset.zip.bad_crc_files.txt \
  dataset
```

修复后再次检查：

```bash
bash scripts/check_zip.sh /data/incoming/dataset.zip
```

最终目标是看到：

```text
unzip_exit=0
bad_crc_count=0
mismatch_count=0
No errors detected in compressed data
```

## 方式 D：修复 ZIP local header 警告

有时 CRC 已经没问题，但 `unzip -t` 仍提示：

```text
mismatching "local" filename
```

这说明 ZIP 容器里的某个 local header 损坏。可以用：

```bash
bash scripts/fix_zip_local_header.sh \
  /data/incoming/dataset.zip \
  dataset/path/to/problem-file.jpg
```

然后再跑：

```bash
bash scripts/check_zip.sh /data/incoming/dataset.zip
```

## 更稳的传输方式

### rsync

如果能 SSH 到服务器，最推荐：

```bash
rsync -avP --append-verify /path/to/dataset.zip user@server:/data/incoming/dataset.zip
```

优点：

- 支持断点续传；
- 适合大文件；
- 比很多 P2P/WebSocket 工具更稳。

### WinSCP / SFTP

Windows 用户可以用 WinSCP。目标文件已存在时，选择：

```text
Resume / Continue / Append
```

不要选 `Overwrite`，除非你想从头开始。

### croc 私有 relay

如果公共 relay 很慢，可以在自己的服务器上开 relay：

```bash
croc relay --host 0.0.0.0 --ports 9009,9010,9011,9012,9013
```

发送端：

```bash
croc --yes --no-compress --relay <SERVER_IP>:9009 send --code <CODE> /path/to/dataset.zip
```

接收端：

```bash
croc --yes --no-compress --relay <SERVER_IP>:9009 <CODE>
```

## 常见问题

### 1. 文件大小一样，是不是就没问题？

不是。

文件大小一样，只能说明字节数量一致，不能说明内容一致。必须看：

```bash
sha256sum dataset.zip
unzip -tq dataset.zip
```

### 2. SHA256 不一样，但 unzip -tq 没错，可以用吗？

多数情况下可以。

如果你对 ZIP 做过删除条目、重新加入条目，ZIP 容器结构会变，整体 SHA256 会变。但只要：

```text
unzip_exit=0
bad_crc_count=0
mismatch_count=0
```

就说明内部文件能正常解压。

### 3. 为什么不直接重传整个大文件？

如果只坏了几十个小文件，重传整个 6GB / 60GB / 600GB 没必要。生成 patch zip 通常只需要几 MB。

### 4. p2pf 速度很快，为什么还会坏？

速度快不等于可靠。长连接、WebSocket、NAT、代理、系统网络切换都可能导致传输异常。大文件尤其要校验。

### 5. 最推荐哪个工具？

如果能用 SSH：

```text
rsync > SFTP/WinSCP > croc private relay > p2pf/croc public relay
```

如果只是临时小文件，p2pf/croc 很方便；如果是论文实验数据集，优先选可校验、可续传方案。

## 发布前脱敏清单

公开日志或脚本前，删掉：

- 私有 IP；
- SSH key 路径；
- token；
- 数据集授权链接；
- 真实 pair code；
- 任何可能包含隐私的信息。

本仓库中的示例都已匿名化。
