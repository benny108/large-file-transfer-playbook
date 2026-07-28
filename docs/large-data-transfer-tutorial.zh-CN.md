# 大数据传输教学指南

这是一份给学生、科研助理、工程同学看的大数据传输入门教程。目标不是记住某一个工具，而是学会一套可靠流程：

```text
选对工具 → 支持断点续传 → 传完校验 → 出错补救 → 记录日志
```

## 0. 先记住一句话

> 大数据不是“传过去就完事”，而是“传过去 + 校验通过”才算完成。

只看文件大小是不够的。大文件可能出现：

- 文件大小一样，但内容损坏；
- 压缩包能看到文件名，但部分文件解压失败；
- 中途断线后重传覆盖，导致浪费时间；
- P2P 工具速度很快，但长连接不稳定。

所以传完后必须检查：

```bash
sha256sum data.zip
unzip -tq data.zip
```

Windows 上对应：

```powershell
Get-FileHash D:\data.zip -Algorithm SHA256
7z t D:\data.zip
```

---

## 1. 先判断你属于哪种场景

### 场景 A：小文件、临时文件

例如几十 MB 的文档、图片、小代码包。

可以用：

```text
微信 / 网盘 / p2pf / croc
```

这类场景主要追求方便。

---

### 场景 B：几 GB 到几十 GB 的数据集

例如医学影像、实验数据、模型权重。

优先使用：

```text
rsync / SFTP / WinSCP
```

原因：

- 稳定；
- 支持断点续传；
- 适合服务器；
- 出问题容易排查。

---

### 场景 C：网络不稳定，或者经常断线

必须优先考虑：

```bash
rsync -avP --append-verify
```

它可以断点续传。中途断了，重新运行同一条命令即可。

---

### 场景 D：两台电脑不在同一个局域网

可以考虑：

```text
croc / p2pf / 私有 relay / SFTP 到中转服务器
```

但是如果是论文实验数据集，建议尽量走：

```text
SSH / SFTP / rsync
```

---

## 2. 最推荐方法：rsync

### 2.1 从本地传到服务器

Linux / macOS：

```bash
rsync -avP --append-verify /path/to/data.zip user@server:/data/path/
```

如果服务器用 SSH key：

```bash
rsync -avP --append-verify \
  -e "ssh -i /path/to/private_key" \
  /path/to/data.zip \
  user@server:/data/path/
```

### 2.2 参数解释

```text
-a              archive 模式，保留文件信息
-v              显示详细过程
-P              显示进度，并保留部分传输文件
--append-verify 断点续传后校验追加内容
-e ssh          指定 SSH 参数
```

### 2.3 中途断了怎么办？

什么都不用改，重新运行同一条命令：

```bash
rsync -avP --append-verify /path/to/data.zip user@server:/data/path/
```

它会从已有部分继续，而不是从头开始。

---

## 3. Windows 最简单方法：WinSCP

如果学生不熟悉命令行，推荐 WinSCP。

### 3.1 使用步骤

1. 打开 WinSCP；
2. 协议选择 `SFTP`；
3. 填服务器 IP；
4. 填用户名；
5. 配置 SSH key 或密码；
6. 连接服务器；
7. 把文件拖到目标目录。

### 3.2 断线后怎么办？

重新上传同一个文件，如果 WinSCP 提示目标文件已存在，选择：

```text
Resume / Continue / Append
```

不要选：

```text
Overwrite
```

除非你确定要从头重传。

---

## 4. 临时 P2P 传输：croc / p2pf

这类工具适合快速传文件，尤其是两台机器不在同一局域网时。

### 4.1 croc

发送端：

```bash
croc send data.zip
```

接收端：

```bash
croc <code>
```

### 4.2 p2pf

发送端：

```bash
p2pf put data.zip
```

接收端：

```bash
p2pf get <code>
```

### 4.3 注意事项

p2pf / croc 很方便，但大文件传输后必须校验：

```bash
sha256sum data.zip
unzip -tq data.zip
```

因为 P2P / WebSocket 工具可能出现：

- 中途断线；
- 连接异常关闭；
- 文件大小一致但内部 CRC 错误；
- 公共 relay 速度慢；
- 代理或网络切换导致连接不稳定。

---

## 5. croc 私有 relay

如果 croc 公共 relay 很慢，可以在自己的服务器上开 relay。

服务器：

```bash
croc relay --host 0.0.0.0 --ports 9009,9010,9011,9012,9013
```

发送端：

```bash
croc --yes --no-compress \
  --relay <SERVER_IP>:9009 \
  send --code <CODE> /path/to/data.zip
```

接收端：

```bash
croc --yes --no-compress \
  --relay <SERVER_IP>:9009 \
  <CODE>
```

适合：

- 公共 relay 很慢；
- 两端不能直接连；
- 有一台公网服务器可用。

---

## 6. 传完必须做的校验

### 6.1 Linux / macOS

```bash
sha256sum data.zip
unzip -tq data.zip
```

如果是普通文件夹，可以用：

```bash
find data_dir -type f | wc -l
du -sh data_dir
```

### 6.2 Windows

```powershell
Get-FileHash D:\data.zip -Algorithm SHA256
7z t D:\data.zip
```

如果看到：

```text
Everything is Ok
```

说明压缩包内部校验通过。

---

## 7. 如果 ZIP 只坏了少量文件怎么办？

不要急着重传整个大文件。

先在接收端找坏文件：

```bash
unzip -t data.zip > test.log 2>&1
awk '/bad CRC/ {print $2}' test.log > bad_crc_files.txt
```

然后把 `bad_crc_files.txt` 发回源机器。

在源机器从原始好 ZIP 里提取这些文件，打成一个小 patch zip。

最后在接收端：

```bash
zip -d data.zip -@ < bad_crc_files.txt
zip -r data.zip data
unzip -tq data.zip
```

本仓库提供了自动化脚本：

```bash
bash scripts/repair_zip_from_patch.sh \
  /data/incoming/data.zip \
  /data/incoming/data_patch.zip \
  /data/incoming/bad_crc_files.txt \
  data
```

---

## 8. 常见错误和处理方法

### 8.1 速度很慢

可能原因：

- 实际走的是 Wi-Fi，不是有线；
- 代理软件影响路由；
- 公共 relay 在国外；
- 上传带宽本身很低；
- 服务器入口带宽受限。

处理：

```text
先测速 → 确认默认路由 → 尽量走有线 → 换 rsync/SFTP → 必要时自建 relay
```

---

### 8.2 中途断了

如果用的是 rsync：

```bash
rsync -avP --append-verify /path/to/data.zip user@server:/data/path/
```

重新运行即可。

如果用的是 scp / p2pf：

```text
多数情况下不能真正断点续传，需要重传或换工具。
```

---

### 8.3 文件大小一样，但 SHA256 不一样

说明内容不同。

继续检查：

```bash
unzip -tq data.zip
```

如果 `unzip` 通过，可能是 ZIP 容器结构变化；如果 `bad CRC`，就是文件内容损坏。

---

### 8.4 unzip 报 bad CRC

说明 ZIP 里某些文件坏了。

处理：

```bash
unzip -t data.zip > test.log 2>&1
awk '/bad CRC/ {print $2}' test.log > bad_crc_files.txt
```

然后只补传这些文件。

---

### 8.5 unzip 报 mismatching local filename

说明 ZIP 容器 header 有损坏。

可以提取该文件后删除重加：

```bash
bash scripts/fix_zip_local_header.sh data.zip path/to/problem-file.jpg
```

---

## 9. 推荐工具优先级

如果能 SSH 到服务器：

```text
rsync > SFTP/WinSCP > croc 私有 relay > p2pf/croc 公共 relay
```

如果只是临时小文件：

```text
p2pf / croc / 网盘
```

如果是论文实验数据集：

```text
rsync / SFTP + hash 校验 + unzip 校验
```

---

## 10. 给学生的标准操作模板

### 发送前

```text
1. 确认文件路径
2. 确认文件大小
3. 计算源文件 SHA256
4. 选择传输工具
```

源机器：

```bash
sha256sum data.zip
```

Windows：

```powershell
Get-FileHash D:\data.zip -Algorithm SHA256
```

### 传输中

```text
1. 记录使用的命令
2. 保存日志
3. 观察速度
4. 不要频繁切换网络
```

### 传输后

```bash
sha256sum data.zip
unzip -tq data.zip
```

### 出问题后

```text
1. 不要立刻删除残缺文件
2. 先看是否可以断点续传
3. 如果只有少量 bad CRC，优先 patch
4. 修复后重新 unzip -tq
```

---

## 11. 一句话版本

> 大数据传输的正确流程是：优先用支持断点续传的工具，传完做 hash 和解压校验；如果只坏少量文件，就补 patch，不要盲目重传整个大包。
