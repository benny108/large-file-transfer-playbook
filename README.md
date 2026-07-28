# Large File Transfer Playbook

> 中文版说明见：[README.zh-CN.md](README.zh-CN.md)
- Tutorial in Chinese: [Large Data Transfer Tutorial](docs/large-data-transfer-tutorial.zh-CN.md)

A practical playbook for transferring large dataset archives across machines when direct LAN transfer is unavailable or unreliable.

This repository documents a robust workflow for:

- sending multi-GB dataset archives between Windows/macOS/Linux/remote servers;
- detecting silent transfer corruption;
- repairing a corrupted ZIP by sending only damaged files as a small patch package;
- falling back to resumable transfer tools when P2P tools are unstable.

> The examples are intentionally anonymized. Replace all hosts, usernames, paths, and pair codes with your own values.

## Core lesson

Do **not** trust file size alone.

For large dataset archives, a transfer can finish with exactly the same byte size while still having corrupted internal files. Always verify using:

```bash
sha256sum dataset.zip
unzip -tq dataset.zip
```

If `unzip -tq` reports `bad CRC`, the archive content is damaged even if the size matches.

## Recommended decision tree

```text
Need fast one-off transfer?
  ├─ Try P2P tool such as p2pf/croc
  ├─ Immediately verify with sha256 + unzip -t
  └─ If corruption occurs, patch only bad files

Need reliability / resumability?
  ├─ Use rsync -avP --append-verify
  ├─ Or use WinSCP/SFTP with Resume/Continue
  └─ Avoid non-resumable tools for unstable links

Need transfer through public internet?
  ├─ Prefer direct SSH/SFTP/rsync if server is reachable
  ├─ Otherwise use croc with a private relay
  └─ Avoid long-lived browser/WebSocket transfer for huge files unless verified
```

## Workflow A: receive with p2pf on a Linux server

Start sender on the source machine, then run on the destination server:

```bash
mkdir -p /data/incoming
cd /data/incoming
nohup /opt/p2pf/p2pf get <PAIR_CODE> > p2pf-<PAIR_CODE>.log 2>&1 < /dev/null &
echo $! > p2pf-<PAIR_CODE>.pid
```

Monitor:

```bash
cd /data/incoming
pid=$(cat p2pf-<PAIR_CODE>.pid)
ps -p "$pid" -o pid=,etime=,stat=,cmd=
tr '\r' '\n' < p2pf-<PAIR_CODE>.log | tail -n 20
stat -c 'bytes=%s' dataset.zip
```

Or use the helper:

```bash
bash scripts/p2pf_receive.sh <PAIR_CODE> /data/incoming /opt/p2pf/p2pf
```

## Workflow B: verify ZIP integrity

```bash
bash scripts/check_zip.sh /data/incoming/dataset.zip
```

This creates:

```text
dataset.zip.test.log
dataset.zip.bad_crc_files.txt
```

If the output says:

```text
bad_crc_count=0
mismatch_count=0
```

then the ZIP is usable.

## Workflow C: repair corrupted ZIP using a small patch

If only a small number of files are corrupted:

1. Send `*.bad_crc_files.txt` back to the source machine.
2. On the source machine, extract only those files from the original good ZIP.
3. Create a small `patch.zip`.
4. Transfer `patch.zip` to the server.
5. Verify `patch.zip`.
6. Delete the bad entries from the corrupted ZIP and re-add the good files from patch.
7. Run `unzip -tq` again.

On Windows with 7-Zip installed, generate a patch package:

```powershell
powershell -ExecutionPolicy Bypass -File scripts/New-ZipPatchFromBadList.ps1 `
  -SourceZip "D:\dataset.zip" `
  -BadList "D:\bad_crc_files.txt" `
  -OutputZip "D:\dataset_patch.zip" `
  -StripPrefix "dataset/"
```

On Linux server, apply the patch:

```bash
bash scripts/repair_zip_from_patch.sh \
  /data/incoming/dataset.zip \
  /data/incoming/dataset_patch.zip \
  /data/incoming/dataset.zip.bad_crc_files.txt \
  dataset
```

Then verify again:

```bash
bash scripts/check_zip.sh /data/incoming/dataset.zip
```

## Workflow D: resumable alternatives

### rsync

Best option when SSH is available:

```bash
rsync -avP --append-verify /path/to/dataset.zip user@server:/data/incoming/dataset.zip
```

### WinSCP / SFTP

Use WinSCP and choose:

```text
Resume / Continue / Append
```

when a partially uploaded file exists. Avoid `Overwrite` unless restarting from zero.

### croc with private relay

If direct SSH is not convenient, use a private relay on a reachable server:

```bash
croc relay --host 0.0.0.0 --ports 9009,9010,9011,9012,9013
```

Sender:

```bash
croc --yes --no-compress --relay <SERVER_IP>:9009 send --code <CODE> /path/to/dataset.zip
```

Receiver:

```bash
croc --yes --no-compress --relay <SERVER_IP>:9009 <CODE>
```

## Why patching works

ZIP stores CRC checksums for each member file. If only a few member files fail CRC, the rest of the archive can still be valid. Replacing only the corrupted entries is faster than re-transferring the entire archive.

Important: after patching, the whole ZIP SHA256 may change because the container metadata changes. That is normal. The authoritative final check is:

```bash
unzip -tq dataset.zip
```

## Public-safety checklist

Before publishing logs or commands, remove:

- private IP addresses;
- SSH key paths;
- access tokens;
- dataset credentials;
- signed URLs;
- real patient identifiers if any logs contain them.

## License

MIT
