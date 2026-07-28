# Case Study: Repairing a Corrupted Multi-GB Dataset ZIP

This case study summarizes a real-world pattern:

1. A multi-GB ZIP was transferred with a P2P/WebSocket-based tool.
2. The received file size matched the original byte-for-byte.
3. The SHA256 did not match.
4. `unzip -t` found a small number of `bad CRC` member files.
5. Instead of re-sending the full archive, only the corrupted files were extracted from the good source ZIP and sent as a small patch ZIP.
6. The destination ZIP was repaired by deleting bad entries and re-adding good entries.
7. Final `unzip -tq` passed with no CRC or local header warnings.

## Key commands

```bash
unzip -t dataset.zip > dataset.zip.test.log 2>&1
awk '/bad CRC/ {print $2}' dataset.zip.test.log > bad_crc_files.txt
```

Patch application:

```bash
zip -d dataset.zip -@ < bad_crc_files.txt
zip -r dataset.zip dataset
unzip -tq dataset.zip
```

## Takeaway

For large scientific datasets, always keep a verification log. A file can have the correct size but still contain corrupted internal members.
