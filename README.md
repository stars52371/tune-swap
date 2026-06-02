# tune-swap

Linux swap/memory tuning TUI script.

## Usage

```bash
chmod +x tune-swap.sh
sudo ./tune-swap.sh
```

Optionally set language:

```bash
sudo ./tune-swap.sh --lang=zh   # Chinese
sudo ./tune-swap.sh --lang=en   # English
```

## What it tunes

| Parameter | Description |
|-----------|-------------|
| `vm.swappiness` | Prefer reclaiming cache vs swapping |
| `vm.page-cluster` | Swap readahead page count |
| `vm.watermark_scale_factor` | Memory watermark spacing |
| `vm.vfs_cache_pressure` | Dentry/inode cache reclaim rate |
| ZRAM | In-memory compressed swap |

Changes are persisted to `/etc/sysctl.d/99-swap.conf`.

## Rollback

```bash
sudo rm /etc/sysctl.d/99-swap.conf
sudo sysctl vm.swappiness=60 vm.page-cluster=3 vm.watermark_scale_factor=10 vm.vfs_cache_pressure=100
```

## License

MIT
