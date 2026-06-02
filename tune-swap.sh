#!/bin/bash
# tune-swap.sh — Linux swap/memory tuning TUI
# 持久性说明：参数写入 /etc/sysctl.d/99-swap.conf，重启后依然有效。
# 如需恢复默认：sudo rm /etc/sysctl.d/99-swap.conf 并重启或手动 sysctl 还原。
# 语言：自动检测 $LANG，也支持 TUNE_SWAP_LANG=zh|en 手动指定。

RED=$'\033[0;31m'; GREEN=$'\033[0;32m'; YELLOW=$'\033[1;33m'
CYAN=$'\033[0;36m'; WHITE=$'\033[1;37m'; NC=$'\033[0m'
DIM=$'\033[2m'; REV=$'\033[7m'

# ═══════════════════════════════ i18n
declare -A MSG

detect_lang() {
    local lang="${TUNE_SWAP_LANG:-${LC_MESSAGES:-${LANG:-en_US.UTF-8}}}"
    case "${lang:0:2}" in
        zh) LANG_CUR="zh" ;;
        *)  LANG_CUR="en" ;;
    esac
}

_T() { printf '%s' "${MSG[$1]:-$1}"; }
_F() { local f; printf -v f '%s' "${MSG[$1]:-$1}"; shift; printf "$f" "$@"; }

load_lang_zh() {
    # ── Navigation & chrome ──
    MSG[nav.hint]="↑↓ 导航  Enter 确认  q 退出"
    MSG[misc.selected]="已选: "
    MSG[misc.sudo_warn]="⚠ 需要 sudo 权限。后续操作会提示输入密码。"
    MSG[misc.cancelled]="已取消，未做任何改动。"
    MSG[step.subtitle]="第%d步/共%d步"
    MSG[step.subtitle_opt]="第%d步/共%d步（可选）"

    # ── System info ──
    MSG[sys.title]="${CYAN}┌── 系统快照 %s┐${NC}"
    MSG[sys.kernel]="${CYAN}│${NC} 内核   : ${GREEN}%s${NC}  |  ${GREEN}%s${NC}"
    MSG[sys.memory]="${CYAN}│${NC} 内存   : ${GREEN}%s GiB 总量${NC}  /  ${GREEN}%s GiB 可用${NC}"
    MSG[sys.swap]="${CYAN}│${NC} Swap   : ${GREEN}%s GiB 总量${NC}  /  ${GREEN}%s GiB 已用${NC}  [${DIM}%s${NC}]"
    MSG[sys.rootfs]="${CYAN}│${NC} 根分区 : ${GREEN}%s${NC}"
    MSG[sys.current]="${CYAN}│${NC} 当前: sw=${YELLOW}%s${NC} pc=${YELLOW}%s${NC} wm=${YELLOW}%s${NC} cp=${YELLOW}%s${NC} min=${YELLOW}%s${NC}"
    MSG[sys.pressure]="${CYAN}│${NC} 压力   : ${DIM}%s${NC}"
    MSG[sys.bottom]="${CYAN}└──────────────────────────────────────────────┘${NC}"

    # ── Explanations: swappiness ──
    MSG[expl.vm.swappiness.1]="${CYAN}┌─ 什么是 vm.swappiness？%s─┐${NC}"
    MSG[expl.vm.swappiness.2]="${CYAN}│${NC} 控制内核对以下两者的偏向程度：                    ${CYAN}│${NC}"
    MSG[expl.vm.swappiness.3]="${CYAN}│${NC}  a) 丢弃文件缓存（快，但丢失热缓存）   ${CYAN}│${NC}"
    MSG[expl.vm.swappiness.4]="${CYAN}│${NC}  b) 换出匿名页（慢，但保留文件缓存）   ${CYAN}│${NC}"
    MSG[expl.vm.swappiness.5]="${CYAN}│${NC}                                                   ${CYAN}│${NC}"
    MSG[expl.vm.swappiness.6]="${CYAN}│${NC} 低值 → 更流畅（应用留在内存）              ${CYAN}│${NC}"
    MSG[expl.vm.swappiness.7]="${CYAN}│${NC} 高值 → 更能扛住内存压力（保留缓存）   ${CYAN}│${NC}"
    MSG[expl.vm.swappiness.8]="${CYAN}│${NC} 范围: 0~200   默认: 60                ${CYAN}│${NC}"
    MSG[expl.vm.swappiness.9]="${CYAN}└──────────────────────────────────────────────────┘${NC}"
    MSG[expl.vm.swappiness.count]=9

    # ── Explanations: page-cluster ──
    MSG[expl.vm.page-cluster.1]="${CYAN}┌─ 什么是 vm.page-cluster？%s─┐${NC}"
    MSG[expl.vm.page-cluster.2]="${CYAN}│${NC} swap-in 预读页数 = 2^N（N=page-cluster）     ${CYAN}│${NC}"
    MSG[expl.vm.page-cluster.3]="${CYAN}│${NC} 每页=4KB。控制 swap 预读（readahead），不影响写出。 ${CYAN}│${NC}"
    MSG[expl.vm.page-cluster.4]="${CYAN}│${NC}  小 N → IOPS 瓶颈（NVMe 上性能差）        ${CYAN}│${NC}"
    MSG[expl.vm.page-cluster.5]="${CYAN}│${NC}  大 N → 带宽更高，但可能浪费      ${CYAN}│${NC}"
    MSG[expl.vm.page-cluster.6]="${CYAN}│${NC} NVMe 适合较大块（减少 IOPS 开销）       ${CYAN}│${NC}"
    MSG[expl.vm.page-cluster.7]="${CYAN}│${NC} HDD 适合较小块（避免磁头抖动）    ${CYAN}│${NC}"
    MSG[expl.vm.page-cluster.8]="${CYAN}│${NC} 默认: 3（2^3=8 页=32KB）                   ${CYAN}│${NC}"
    MSG[expl.vm.page-cluster.9]="${CYAN}└──────────────────────────────────────────────────┘${NC}"
    MSG[expl.vm.page-cluster.count]=9

    # ── Explanations: watermark ──
    MSG[expl.vm.watermark_scale_factor.1]="${CYAN}┌─ 什么是 watermark_scale_factor？%s─┐${NC}"
    MSG[expl.vm.watermark_scale_factor.2]="${CYAN}│${NC} 设置内存水位线间距（high/low/min） ${CYAN}│${NC}"
    MSG[expl.vm.watermark_scale_factor.3]="${CYAN}│${NC} 增大间距 → kswapd 更早被唤醒来回收      ${CYAN}│${NC}"
    MSG[expl.vm.watermark_scale_factor.4]="${CYAN}│${NC} 默认间距 = 内存 × 0.1%（极小！）                 ${CYAN}│${NC}"
    MSG[expl.vm.watermark_scale_factor.5]="${CYAN}│${NC}                                                   ${CYAN}│${NC}"
    MSG[expl.vm.watermark_scale_factor.6]="${CYAN}│${NC} 问题：突发分配击穿 min 水位线      ${CYAN}│${NC}"
    MSG[expl.vm.watermark_scale_factor.7]="${CYAN}│${NC} → 触发直接回收（同步、阻塞） ${CYAN}│${NC}"
    MSG[expl.vm.watermark_scale_factor.8]="${CYAN}│${NC} 修复：增大因子 → kswapd 提前 swap  ${CYAN}│${NC}"
    MSG[expl.vm.watermark_scale_factor.9]="${CYAN}└──────────────────────────────────────────────────┘${NC}"
    MSG[expl.vm.watermark_scale_factor.count]=9

    # ── Explanations: cache_pressure ──
    MSG[expl.vm.vfs_cache_pressure.1]="${CYAN}┌─ 什么是 vm.vfs_cache_pressure？%s─┐${NC}"
    MSG[expl.vm.vfs_cache_pressure.2]="${CYAN}│${NC} 控制 dentry/inode 缓存的回收速度     ${CYAN}│${NC}"
    MSG[expl.vm.vfs_cache_pressure.3]="${CYAN}│${NC}  dentry: 路径→inode 映射（加速文件查找）  ${CYAN}│${NC}"
    MSG[expl.vm.vfs_cache_pressure.4]="${CYAN}│${NC}  inode: 文件元数据（加速 stat/open）    ${CYAN}│${NC}"
    MSG[expl.vm.vfs_cache_pressure.5]="${CYAN}│${NC}  < 100 → 回收减慢 → 缓存驻留更久     ${CYAN}│${NC}"
    MSG[expl.vm.vfs_cache_pressure.6]="${CYAN}│${NC}  > 100 → 回收加快 → 更多内存给应用       ${CYAN}│${NC}"
    MSG[expl.vm.vfs_cache_pressure.7]="${CYAN}│${NC} 降低 → 内核更倾向 swap 而非丢弃缓存   ${CYAN}│${NC}"
    MSG[expl.vm.vfs_cache_pressure.8]="${CYAN}│${NC} 与高 swappiness 互补，强化 swap 调优        ${CYAN}│${NC}"
    MSG[expl.vm.vfs_cache_pressure.9]="${CYAN}└──────────────────────────────────────────────────┘${NC}"
    MSG[expl.vm.vfs_cache_pressure.count]=9

    # ── Explanations: ZRAM ──
    MSG[expl.ZRAM.1]="${CYAN}┌─ 什么是 ZRAM？%s─┐${NC}"
    MSG[expl.ZRAM.2]="${CYAN}│${NC} 在内存中创建压缩块设备，挂载为 swap。  ${CYAN}│${NC}"
    MSG[expl.ZRAM.3]="${CYAN}│${NC} 数据实时压缩（zstd 压缩比约 3:1）。   ${CYAN}│${NC}"
    MSG[expl.ZRAM.4]="${CYAN}│${NC}  磁盘 swap: 延迟 ~200μs  带宽 ~3GB/s    ${CYAN}│${NC}"
    MSG[expl.ZRAM.5]="${CYAN}│${NC}  ZRAM:      延迟 ~10μs  带宽 ~10GB/s+   ${CYAN}│${NC}"
    MSG[expl.ZRAM.6]="${CYAN}│${NC}                                                   ${CYAN}│${NC}"
    MSG[expl.ZRAM.7]="${CYAN}│${NC} 双层结构: ZRAM（速度）+ 磁盘 swap（容量）     ${CYAN}│${NC}"
    MSG[expl.ZRAM.8]="${CYAN}│${NC} 适用: 大型编译、虚拟机、数据处理、AI   ${CYAN}│${NC}"
    MSG[expl.ZRAM.9]="${CYAN}└──────────────────────────────────────────────────┘${NC}"
    MSG[expl.ZRAM.count]=9

    # ── Explanations: Summary ──
    MSG[expl.Summary.1]="${CYAN}┌─ 检查你的选择%s─┐${NC}"
    MSG[expl.Summary.2]="${CYAN}│${NC} 应用前请检查参数变更。         ${CYAN}│${NC}"
    MSG[expl.Summary.3]="${CYAN}│${NC} 所有改动可逆 — 回滚方法见下方。  ${CYAN}│${NC}"
    MSG[expl.Summary.4]="${CYAN}│${NC} 确认后将写入 /etc/sysctl.d/99-swap.conf       ${CYAN}│${NC}"
    MSG[expl.Summary.5]="${CYAN}│${NC} 并通过 sysctl 立即生效。                  ${CYAN}│${NC}"
    MSG[expl.Summary.6]="${CYAN}│${NC} 已写入 /etc/sysctl.d/，重启后持续生效。    ${CYAN}│${NC}"
    MSG[expl.Summary.7]="${CYAN}│${NC}                                                   ${CYAN}│${NC}"
    MSG[expl.Summary.8]="${CYAN}│${NC}                                                   ${CYAN}│${NC}"
    MSG[expl.Summary.9]="${CYAN}└──────────────────────────────────────────────────┘${NC}"
    MSG[expl.Summary.count]=9

    # ── Summary page ──
    MSG[sum.title]="汇总 — 应用前检查"
    MSG[sum.changes]="── 参数变更 ──"
    MSG[sum.effects]="── 预期效果 ──"
    MSG[sum.effect_kswapd]="• kswapd 更早唤醒，积极 swap"
    MSG[sum.effect_throughput]="• Swap 吞吐: %sx 倍提升"
    MSG[sum.effect_zram]="• ZRAM 第一层: ~10us 延迟 vs 磁盘 ~200us"
    MSG[sum.prompt]="请选择操作:"
    MSG[sum.apply_btn]="[应用]  保存并应用所有改动"
    MSG[sum.cancel_btn]="[取消]  放弃并退出"
    MSG[sum.rollback]="回滚: sudo rm /etc/sysctl.d/99-swap.conf && sudo sysctl vm.swappiness=60 ..."
    MSG[sum.apply_desc]="将参数写入 /etc/sysctl.d/99-swap.conf 并通过 sysctl 立即应用。\n\n改动立即生效，且写入配置文件，重启后持续有效。\n\nswappiness: %s→%s  page-cluster: %s→%s\nwatermark: %s→%s  cache_pressure: %s→%s\n%s"
    MSG[sum.cancel_desc]="退出且不做任何改动。\n所有内核参数保持原样。\n你可以随时重新运行此脚本。"
    MSG[sum.zram_enabled]="ZRAM: 已启用 (%s)"
    MSG[sum.zram_disabled]="ZRAM: 未启用"
    MSG[sum.zram_skip]="跳过"
    MSG[sum.none]="无"

    # ── Apply actions ──
    MSG[act.applying]=">>> 正在应用参数..."
    MSG[act.sysctl_done]="✓ 已应用 sysctl"
    MSG[act.config_comment]="持久配置，由 tune-swap.sh 于 %s 生成"
    MSG[act.config_written]="✓ /etc/sysctl.d/99-swap.conf 已写入"
    MSG[act.pkg_unknown]="⚠ 未识别的包管理器，请手动安装 zram-generator"
    MSG[act.zram_started]="✓ ZRAM 已启动"
    MSG[act.final_params]="── 最终参数 ──"
    MSG[act.swap_devices]="── Swap 设备 ──"
    MSG[act.all_done]="全部完成！  验证: watch -n1 free -h"

    # ── Swap file creation ──
    MSG[swap.creating]="── 创建 swap 文件 ──"
    MSG[swap.info]="  路径: %s  大小: %s MB  文件系统: %s"
    MSG[swap.zfs_unsupported]="ZFS 不支持 swap 文件，请改用 ZRAM。"
    MSG[swap.btrfs_cow]="btrfs 检测：正在禁用 CoW (写时复制)..."
    MSG[swap.chattr_fail]="chattr +C 失败，swap 文件在 btrfs 上可能不安全。"
    MSG[swap.writing]="  正在写入 (dd)..."
    MSG[swap.create_fail]="创建文件失败"
    MSG[swap.fail]="失败"
    MSG[swap.fstab_written]="✓ 已写入 /etc/fstab，重启后自动挂载"
    MSG[swap.done]="Swap 文件创建完成！"

    # ── Swap wizard ──
    MSG[wiz.no_swap]="⚠ 未检测到 swap 设备"
    MSG[wiz.no_swap_desc]="没有 swap 时内核无法换出匿名页，内存压力下只能 OOM Kill 进程。"
    MSG[wiz.info]="  根分区格式: %-6s  可用空间: %4s GiB  建议 swap: %4s MB       "
    MSG[wiz.opt1_zfs]="[1] 创建 swap 文件 — ZFS 不支持，已禁用"
    MSG[wiz.opt1]="[1] 创建 swap 文件 (dd, 约需 %s 秒)"
    MSG[wiz.opt2]="[2] 启用 ZRAM（内存压缩 swap，即时生效）"
    MSG[wiz.opt3]="[3] swap 文件 + ZRAM 双层"
    MSG[wiz.opt4]="[4] 跳过，仅做 sysctl 调参（无 swap 时效果有限）"
    MSG[wiz.opt_custom]="[c] 自定义 swap 文件大小"
    MSG[wiz.opt_quit]="[q] 退出"
    MSG[wiz.prompt]="你的选择 [1-4/c/q]: "
    MSG[wiz.zfs_retry]="ZFS 不支持 swap 文件，请选择其他选项。"
    MSG[wiz.create_fail]="创建失败，请检查权限和磁盘空间。"
    MSG[wiz.zfs_zram_only]="ZFS 不支持 swap 文件，将仅启用 ZRAM。"
    MSG[wiz.swap_fail_zram]="swap 文件创建失败，将仅启用 ZRAM。"
    MSG[wiz.skip_msg]="跳过 swap 创建，将直接进入 sysctl 调参。"
    MSG[wiz.skip_note]="注意：无 swap 时 swappiness/page-cluster 的调优效果有限。"
    MSG[wiz.custom_prompt]="输入 swap 文件大小 (MB): "
    MSG[wiz.invalid_size]="无效大小。"
    MSG[wiz.invalid_choice]="无效选择，请重试。"

    # ── Prompts ──
    MSG[prompt.custom_swappiness]="自定义 swappiness 值 (0-200): "
    MSG[prompt.custom_page_cluster]="自定义 page-cluster 值: "
    MSG[prompt.custom_watermark]="自定义 watermark 值 (1-3000): "
    MSG[prompt.custom_cache_pressure]="自定义 cache_pressure 值 (0-200): "
    MSG[prompt.zram_size]="ZRAM 大小 (GiB): "

    # ── ZRAM algorithm ──
    MSG[zram.algo_title]="── ZRAM 压缩算法 ──"
    MSG[zram.algo_zstd]="zstd      (压缩比 ~3:1，速度与压缩率均衡)"
    MSG[zram.algo_lz4]="lz4                      (压缩比 ~2.5:1，速度更快)"
    MSG[zram.algo_lzorle]="lzo-rle                  (压缩比 ~2.2:1，极速)"
    MSG[zram.prompt]="你的选择 [1-3, 默认 1]: "

    # ── Option labels & descriptions: swappiness ──
    MSG[opt.swp.1.label]="1. swappiness = 10   保守"
    MSG[opt.swp.1.desc]="适合大内存桌面（32GB+）。\n几乎不 swap，除非濒临 OOM。\n最流畅 — 应用全在内存。\n\n!!! 内存密集型任务可能 OOM。\n不适合：虚拟机、编译、AI。"
    MSG[opt.swp.2.label]="2. swappiness = 60   内核默认"
    MSG[opt.swp.2.desc]="通用服务器默认值。\n可用内存低于约 40% 时\n开始考虑 swap。\n\n偏向丢弃缓存而非 swap —\n桌面负载下 swap 滞后。\n安全但不积极。"
    MSG[opt.swp.3.label]="3. swappiness = 100  对等优先级"
    MSG[opt.swp.3.desc]="回收缓存 ≈ swap 成本。\nswap 活跃但不过度激进。\n\n日常可能换出冷页面；\n切回时有短暂延迟。\n适合：轻度编译 / 虚拟机。"
    MSG[opt.swp.4.label]="4. swappiness = 120  积极"
    MSG[opt.swp.4.desc]="优先 swap 而非丢弃缓存。\n在内存密集型任务中\n尽早持续换出冷页。\n\n约 200MB-1GB 冷数据可能\n驻留 swap（不影响当前操作）。\n\n适合场景：编译 / 虚拟机 /\n容器 / 数据处理 / AI 推理。"
    MSG[opt.swp.5.label]="5. swappiness = 150  非常激进"
    MSG[opt.swp.5.desc]="极度偏爱 swap。\n几乎不丢弃文件缓存。\n\n对内存压力反应极快，\n缓存永不丢失。\n\n不适合频繁切换多个\n应用的桌面用户。"
    MSG[opt.swp.6.label]="6. swappiness = 200  最大激进"
    MSG[opt.swp.6.desc]="只 swap，不回收缓存。\n仅适合 2-4GB 内存 + 快速 swap。\n\n用例：树莓派、老旧笔记本、\n内存紧缺的 VPS。\n不适合通用桌面。"
    MSG[opt.swp.c.label]="c. 自定义 (0 ~ 200)"
    MSG[opt.swp.c.desc]="输入 0-200 之间的整数。\n0  = 仅空闲+文件页低于高水位才 swap\n60 = 内核默认\n100= 对等优先级\n120= 积极\n200= 全部 swap"

    # ── Option labels & descriptions: page-cluster ──
    MSG[opt.pc.1.label]="1. page-cluster = 3  默认(32KB)"
    MSG[opt.pc.1.desc]="默认: 2^3 = 8 页 = 32KB。\n适合 HDD — 小块顺序写\n更可预测。\n\nNVMe 上：每次 I/O 仅 32KB →\nIOPS 过多，限制吞吐。\n!!! 严重限制 NVMe swap 性能。"
    MSG[opt.pc.2.label]="2. page-cluster = 4  (64KB)"
    MSG[opt.pc.2.desc]="2^4 = 16 页 = 64KB。\n比默认翻倍，仍偏保守。\n适合 SATA SSD 或混合负载。\nNVMe 上改善有限。"
    MSG[opt.pc.3.label]="3. page-cluster = 5  (128KB)"
    MSG[opt.pc.3.desc]="2^5 = 32 页 = 128KB/次预读。\nNVMe 上 4 倍吞吐提升，\n几乎无延迟代价。\n\n大块连续分配（数组、缓冲区、\n张量）在 swap 上物理连续 —\n浪费极少。NVMe SSD + swap\n下的甜点值。"
    MSG[opt.pc.4.label]="4. page-cluster = 6  (256KB)"
    MSG[opt.pc.4.desc]="2^6 = 64 页 = 256KB。\n更激进的预读量。\n当确知 swap 数据高度连续\n时效果最佳。\n\n风险：碎片化 → 吸入\n无关页 → 浪费带宽。"
    MSG[opt.pc.c.label]="c. 自定义"
    MSG[opt.pc.c.desc]="输入任意非负整数。\n每单位: 2^N × 4KB。\n3=32KB  4=64KB  5=128KB  6=256KB"

    # ── Option labels & descriptions: watermark ──
    MSG[opt.wm.1.label]="1. watermark = 10    默认"
    MSG[opt.wm.1.desc]="默认间距 = 内存 × 0.1%。\n21GB 系统约 21MB。\n\nkswapd 仅在内存几乎耗尽时\n才被唤醒。突发分配\n击穿 min 水位线 → 直接\n回收（阻塞，损害性能）。\n!!! 内存压力下 kswapd 滞后。"
    MSG[opt.wm.2.label]="2. watermark = 50    较早"
    MSG[opt.wm.2.desc]="间距 ~105MB（21GB 系统）。\nkswapd 早约 4 倍开始工作。\n\n日常影响可忽略。\n对突发内存分配有中等改善。"
    MSG[opt.wm.3.label]="3. watermark = 100   积极"
    MSG[opt.wm.3.desc]="间距 ~210MB。仍有 ~400MB+\n可用内存时就开始后台 swap。\n\n代价：约 100-200MB 预留缓冲。\n内存充裕时微不足道。\n适用于大多数有内存\n压力场景的常用值。"
    MSG[opt.wm.4.label]="4. watermark = 200   非常早"
    MSG[opt.wm.4.desc]="间距 ~420MB。kswapd 非常早介入。\n\n适合频繁剧烈场景：\n编译 + 虚拟机 + 浏览器同时运行。\n代价：约 400MB 预留内存。"
    MSG[opt.wm.5.label]="5. watermark = 500   极端"
    MSG[opt.wm.5.desc]="间距 ~1GB。极端提前 swap。\n\n适合：极小内存 + 极快 swap。\n代价：约 1GB 浪费为缓冲。\n在现代 >= 16GB 设备上\n通常没必要。"
    MSG[opt.wm.c.label]="c. 自定义 (1 ~ 3000)"
    MSG[opt.wm.c.desc]="输入 1-3000 的整数。\n上限为总内存的 30%。\n10=默认  100=较常用\n越大 = kswapd 越早醒来。"

    # ── Option labels & descriptions: cache_pressure ──
    MSG[opt.cp.1.label]="1. cache_press = 100  默认"
    MSG[opt.cp.1.desc]="保持内核默认。\n正常回收速度。\n\n对 swap 调优影响不大。\n安全选择 — 不会出错。"
    MSG[opt.cp.2.label]="2. cache_press = 50   减速"
    MSG[opt.cp.2.desc]="回收速度减半。\ndentry/inode 驻留更久。\n\n好处：文件浏览更流畅、\nfind/grep/locate 更快、\n编译时磁盘 IO 减少、Git 更快。\n\n代价：200-500MB 额外缓存。\n!!! 勿设 <10 — 缓存不回收，\n反而把应用页挤进 swap。"
    MSG[opt.cp.3.label]="3. cache_press = 10   极慢"
    MSG[opt.cp.3.desc]="极度保留缓存。\n\n适合文件服务器 / 频繁文件 IO。\n风险：缓存膨胀至数 GB，\n过早挤出匿名页。\n不推荐桌面使用。"
    MSG[opt.cp.c.label]="c. 自定义 (0 ~ 200)"
    MSG[opt.cp.c.desc]="0 = 永不回收（危险！）\n100 = 正常速度\n200 = 双倍速度\n\n更低 → 缓存更顽固 →\n内核更倾向 swap 而非回收缓存。"

    # ── Option labels & descriptions: ZRAM ──
    MSG[opt.zram.1.label]="1. 跳过 ZRAM"
    MSG[opt.zram.1.desc]="不启用 ZRAM。\n依靠 sysctl 调优 + 现有磁盘 swap。\n多数场景足够。\n\n以后可以重新运行本脚本\n来启用 ZRAM。"
    MSG[opt.zram.2.label]="2. ram/4 (~5 GiB)    保守"
    MSG[opt.zram.2.desc]="约 5GB ZRAM 可容纳 ~15GB 压缩数据。\n入门选择。\n\n如果 swap 溢出 ZRAM，会自动\n回退到磁盘 swap。\n内存占用低，安全。"
    MSG[opt.zram.3.label]="3. ram/2 (~10 GiB)   均衡"
    MSG[opt.zram.3.desc]="最多 8GB ZRAM。几乎所有日常\nswap 在超快 ZRAM 中完成。\n磁盘 swap 仅作最后兜底。\n\n不再需要时 ZRAM 内存自动释放。\n\n适合 16GB+ 桌面，有编译 /\n虚拟机 / 数据处理需求。"
    MSG[opt.zram.4.label]="4. ram (~21 GiB)     激进"
    MSG[opt.zram.4.desc]="!!! 强烈不推荐 !!!\n物理内存被 ZRAM 占满 →\nswap 抖动 → 性能极差。\n\n仅适合 2-4GB 老旧设备，\n聊胜于无。"
    MSG[opt.zram.c.label]="c. 自定义 (GiB)"
    MSG[opt.zram.c.desc]="输入 ZRAM 大小（GiB）。\n\n常用范围：ram/4 到 ram/2。\n过大 = swap 抖动。\nzstd 压缩比约 3:1。"
}

load_lang_en() {
    # ── Navigation & chrome ──
    MSG[nav.hint]="↑↓ Navigate  Enter Select  q Quit"
    MSG[misc.selected]="Selected: "
    MSG[misc.sudo_warn]="⚠ sudo access required. You will be prompted for password."
    MSG[misc.cancelled]="Cancelled, no changes made."
    MSG[step.subtitle]="Step %d/%d"
    MSG[step.subtitle_opt]="Step %d/%d (optional)"

    # ── System info ──
    MSG[sys.title]="${CYAN}┌── System Snapshot %s┐${NC}"
    MSG[sys.kernel]="${CYAN}│${NC} Kernel  : ${GREEN}%s${NC}  |  ${GREEN}%s${NC}"
    MSG[sys.memory]="${CYAN}│${NC} Memory  : ${GREEN}%s GiB total${NC}  /  ${GREEN}%s GiB avail${NC}"
    MSG[sys.swap]="${CYAN}│${NC} Swap    : ${GREEN}%s GiB total${NC}  /  ${GREEN}%s GiB used${NC}  [${DIM}%s${NC}]"
    MSG[sys.rootfs]="${CYAN}│${NC} Root FS : ${GREEN}%s${NC}"
    MSG[sys.current]="${CYAN}│${NC} Current : sw=${YELLOW}%s${NC} pc=${YELLOW}%s${NC} wm=${YELLOW}%s${NC} cp=${YELLOW}%s${NC} min=${YELLOW}%s${NC}"
    MSG[sys.pressure]="${CYAN}│${NC} Pressure: ${DIM}%s${NC}"
    MSG[sys.bottom]="${CYAN}└──────────────────────────────────────────────┘${NC}"

    # ── Explanations: swappiness ──
    MSG[expl.vm.swappiness.1]="${CYAN}┌─ What is vm.swappiness?%s─┐${NC}"
    MSG[expl.vm.swappiness.2]="${CYAN}│${NC} Controls the kernel's preference between:     ${CYAN}│${NC}"
    MSG[expl.vm.swappiness.3]="${CYAN}│${NC}  a) reclaiming file cache (fast, loses hot cache)${CYAN}│${NC}"
    MSG[expl.vm.swappiness.4]="${CYAN}│${NC}  b) swapping anonymous pages (slow, keeps cache) ${CYAN}│${NC}"
    MSG[expl.vm.swappiness.5]="${CYAN}│${NC}                                                   ${CYAN}│${NC}"
    MSG[expl.vm.swappiness.6]="${CYAN}│${NC} Low  → smoother (apps stay in RAM)          ${CYAN}│${NC}"
    MSG[expl.vm.swappiness.7]="${CYAN}│${NC} High → better under memory pressure (keeps cache)${CYAN}│${NC}"
    MSG[expl.vm.swappiness.8]="${CYAN}│${NC} Range: 0~200   Default: 60                  ${CYAN}│${NC}"
    MSG[expl.vm.swappiness.9]="${CYAN}└──────────────────────────────────────────────────┘${NC}"
    MSG[expl.vm.swappiness.count]=9

    # ── Explanations: page-cluster ──
    MSG[expl.vm.page-cluster.1]="${CYAN}┌─ What is vm.page-cluster?%s─┐${NC}"
    MSG[expl.vm.page-cluster.2]="${CYAN}│${NC} swap-in readahead pages = 2^N (N=page-cluster)${CYAN}│${NC}"
    MSG[expl.vm.page-cluster.3]="${CYAN}│${NC} Each page=4KB. Controls swap readahead, not write.${CYAN}│${NC}"
    MSG[expl.vm.page-cluster.4]="${CYAN}│${NC}  Small N → IOPS bottleneck (hurts NVMe perf)${CYAN}│${NC}"
    MSG[expl.vm.page-cluster.5]="${CYAN}│${NC}  Large N → higher bandwidth, possible waste  ${CYAN}│${NC}"
    MSG[expl.vm.page-cluster.6]="${CYAN}│${NC} NVMe: larger blocks (reduce IOPS overhead)   ${CYAN}│${NC}"
    MSG[expl.vm.page-cluster.7]="${CYAN}│${NC} HDD:  smaller blocks (avoid head thrashing)  ${CYAN}│${NC}"
    MSG[expl.vm.page-cluster.8]="${CYAN}│${NC} Default: 3 (2^3=8 pages=32KB)                ${CYAN}│${NC}"
    MSG[expl.vm.page-cluster.9]="${CYAN}└──────────────────────────────────────────────────┘${NC}"
    MSG[expl.vm.page-cluster.count]=9

    # ── Explanations: watermark ──
    MSG[expl.vm.watermark_scale_factor.1]="${CYAN}┌─ What is watermark_scale_factor?%s─┐${NC}"
    MSG[expl.vm.watermark_scale_factor.2]="${CYAN}│${NC} Sets spacing between memory watermarks (high/low/min)${CYAN}│${NC}"
    MSG[expl.vm.watermark_scale_factor.3]="${CYAN}│${NC} Larger gap → kswapd wakes earlier to reclaim ${CYAN}│${NC}"
    MSG[expl.vm.watermark_scale_factor.4]="${CYAN}│${NC} Default gap = RAM × 0.1% (tiny!)             ${CYAN}│${NC}"
    MSG[expl.vm.watermark_scale_factor.5]="${CYAN}│${NC}                                                   ${CYAN}│${NC}"
    MSG[expl.vm.watermark_scale_factor.6]="${CYAN}│${NC} Problem: burst allocations breach min watermark${CYAN}│${NC}"
    MSG[expl.vm.watermark_scale_factor.7]="${CYAN}│${NC} → triggers direct reclaim (sync, blocking)   ${CYAN}│${NC}"
    MSG[expl.vm.watermark_scale_factor.8]="${CYAN}│${NC} Fix: increase factor → kswapd swaps earlier  ${CYAN}│${NC}"
    MSG[expl.vm.watermark_scale_factor.9]="${CYAN}└──────────────────────────────────────────────────┘${NC}"
    MSG[expl.vm.watermark_scale_factor.count]=9

    # ── Explanations: cache_pressure ──
    MSG[expl.vm.vfs_cache_pressure.1]="${CYAN}┌─ What is vm.vfs_cache_pressure?%s─┐${NC}"
    MSG[expl.vm.vfs_cache_pressure.2]="${CYAN}│${NC} Controls dentry/inode cache reclaim rate      ${CYAN}│${NC}"
    MSG[expl.vm.vfs_cache_pressure.3]="${CYAN}│${NC}  dentry: path→inode mapping (faster file lookup)${CYAN}│${NC}"
    MSG[expl.vm.vfs_cache_pressure.4]="${CYAN}│${NC}  inode:  file metadata (faster stat/open)     ${CYAN}│${NC}"
    MSG[expl.vm.vfs_cache_pressure.5]="${CYAN}│${NC}  < 100 → slower reclaim → cache lives longer  ${CYAN}│${NC}"
    MSG[expl.vm.vfs_cache_pressure.6]="${CYAN}│${NC}  > 100 → faster reclaim → more RAM for apps   ${CYAN}│${NC}"
    MSG[expl.vm.vfs_cache_pressure.7]="${CYAN}│${NC} Lower → kernel prefers swap over dropping cache${CYAN}│${NC}"
    MSG[expl.vm.vfs_cache_pressure.8]="${CYAN}│${NC} Complements high swappiness for swap tuning    ${CYAN}│${NC}"
    MSG[expl.vm.vfs_cache_pressure.9]="${CYAN}└──────────────────────────────────────────────────┘${NC}"
    MSG[expl.vm.vfs_cache_pressure.count]=9

    # ── Explanations: ZRAM ──
    MSG[expl.ZRAM.1]="${CYAN}┌─ What is ZRAM?%s─┐${NC}"
    MSG[expl.ZRAM.2]="${CYAN}│${NC} Creates a compressed block device in RAM, used as swap.${CYAN}│${NC}"
    MSG[expl.ZRAM.3]="${CYAN}│${NC} Data compressed in real-time (zstd ratio ~3:1).${CYAN}│${NC}"
    MSG[expl.ZRAM.4]="${CYAN}│${NC}  Disk swap: latency ~200μs  bandwidth ~3GB/s  ${CYAN}│${NC}"
    MSG[expl.ZRAM.5]="${CYAN}│${NC}  ZRAM:      latency ~10μs   bandwidth ~10GB/s+${CYAN}│${NC}"
    MSG[expl.ZRAM.6]="${CYAN}│${NC}                                                   ${CYAN}│${NC}"
    MSG[expl.ZRAM.7]="${CYAN}│${NC} Two-tier: ZRAM (speed) + disk swap (capacity)  ${CYAN}│${NC}"
    MSG[expl.ZRAM.8]="${CYAN}│${NC} Use case: large builds, VMs, data processing, AI${CYAN}│${NC}"
    MSG[expl.ZRAM.9]="${CYAN}└──────────────────────────────────────────────────┘${NC}"
    MSG[expl.ZRAM.count]=9

    # ── Explanations: Summary ──
    MSG[expl.Summary.1]="${CYAN}┌─ Review Your Choices%s─┐${NC}"
    MSG[expl.Summary.2]="${CYAN}│${NC} Review parameter changes before applying.  ${CYAN}│${NC}"
    MSG[expl.Summary.3]="${CYAN}│${NC} All changes are reversible — see rollback below.${CYAN}│${NC}"
    MSG[expl.Summary.4]="${CYAN}│${NC} Upon confirmation, writes to /etc/sysctl.d/99-swap.conf${CYAN}│${NC}"
    MSG[expl.Summary.5]="${CYAN}│${NC} and applies immediately via sysctl.         ${CYAN}│${NC}"
    MSG[expl.Summary.6]="${CYAN}│${NC} Persists across reboots via /etc/sysctl.d/.  ${CYAN}│${NC}"
    MSG[expl.Summary.7]="${CYAN}│${NC}                                                   ${CYAN}│${NC}"
    MSG[expl.Summary.8]="${CYAN}│${NC}                                                   ${CYAN}│${NC}"
    MSG[expl.Summary.9]="${CYAN}└──────────────────────────────────────────────────┘${NC}"
    MSG[expl.Summary.count]=9

    # ── Summary page ──
    MSG[sum.title]="Summary — Review Before Applying"
    MSG[sum.changes]="── Parameter Changes ──"
    MSG[sum.effects]="── Expected Effects ──"
    MSG[sum.effect_kswapd]="• kswapd wakes earlier, swaps proactively"
    MSG[sum.effect_throughput]="• Swap throughput: %sx improvement"
    MSG[sum.effect_zram]="• ZRAM first tier: ~10us latency vs ~200us disk"
    MSG[sum.prompt]="Choose action:"
    MSG[sum.apply_btn]="[Apply]   Save and apply all changes"
    MSG[sum.cancel_btn]="[Cancel]  Discard and exit"
    MSG[sum.rollback]="Rollback: sudo rm /etc/sysctl.d/99-swap.conf && sudo sysctl vm.swappiness=60 ..."
    MSG[sum.apply_desc]="Write parameters to /etc/sysctl.d/99-swap.conf and apply via sysctl immediately.\n\nChanges take effect instantly and persist across reboots.\n\nswappiness: %s→%s  page-cluster: %s→%s\nwatermark: %s→%s  cache_pressure: %s→%s\n%s"
    MSG[sum.cancel_desc]="Exit without making any changes.\nAll kernel parameters remain unchanged.\nYou can re-run this script at any time."
    MSG[sum.zram_enabled]="ZRAM: enabled (%s)"
    MSG[sum.zram_disabled]="ZRAM: disabled"
    MSG[sum.zram_skip]="skip"
    MSG[sum.none]="none"

    # ── Apply actions ──
    MSG[act.applying]=">>> Applying parameters..."
    MSG[act.sysctl_done]="✓ sysctl applied"
    MSG[act.config_comment]="Persistent config, generated by tune-swap.sh on %s"
    MSG[act.config_written]="✓ /etc/sysctl.d/99-swap.conf written"
    MSG[act.pkg_unknown]="⚠ Unrecognized package manager, please install zram-generator manually"
    MSG[act.zram_started]="✓ ZRAM started"
    MSG[act.final_params]="── Final Parameters ──"
    MSG[act.swap_devices]="── Swap Devices ──"
    MSG[act.all_done]="All done!  Verify: watch -n1 free -h"

    # ── Swap file creation ──
    MSG[swap.creating]="── Creating Swap File ──"
    MSG[swap.info]="  Path: %s  Size: %s MB  Filesystem: %s"
    MSG[swap.zfs_unsupported]="ZFS does not support swap files. Use ZRAM instead."
    MSG[swap.btrfs_cow]="btrfs detected: disabling CoW (copy-on-write)..."
    MSG[swap.chattr_fail]="chattr +C failed, swap file on btrfs may be unsafe."
    MSG[swap.writing]="  Writing (dd)..."
    MSG[swap.create_fail]="File creation failed"
    MSG[swap.fail]="Failed"
    MSG[swap.fstab_written]="✓ Added to /etc/fstab, auto-mounted on boot"
    MSG[swap.done]="Swap file created!"

    # ── Swap wizard ──
    MSG[wiz.no_swap]="⚠ No swap device detected"
    MSG[wiz.no_swap_desc]="Without swap, the kernel cannot evict anonymous pages and will resort to OOM-killing processes under memory pressure."
    MSG[wiz.info]="  Root FS: %-6s  Free: %4s GiB  Suggested swap: %4s MB       "
    MSG[wiz.opt1_zfs]="[1] Create swap file — disabled (ZFS unsupported)"
    MSG[wiz.opt1]="[1] Create swap file (dd, ~%s sec)"
    MSG[wiz.opt2]="[2] Enable ZRAM (in-memory compressed swap, instant)"
    MSG[wiz.opt3]="[3] Swap file + ZRAM (two-tier)"
    MSG[wiz.opt4]="[4] Skip, sysctl tuning only (limited without swap)"
    MSG[wiz.opt_custom]="[c] Custom swap file size"
    MSG[wiz.opt_quit]="[q] Quit"
    MSG[wiz.prompt]="Your choice [1-4/c/q]: "
    MSG[wiz.zfs_retry]="ZFS does not support swap files. Choose another option."
    MSG[wiz.create_fail]="Creation failed. Check permissions and disk space."
    MSG[wiz.zfs_zram_only]="ZFS does not support swap files. Enabling ZRAM only."
    MSG[wiz.swap_fail_zram]="Swap file creation failed. Enabling ZRAM only."
    MSG[wiz.skip_msg]="Skipping swap creation, proceeding to sysctl tuning."
    MSG[wiz.skip_note]="Note: swappiness/page-cluster tuning has limited effect without swap."
    MSG[wiz.custom_prompt]="Enter swap file size (MB): "
    MSG[wiz.invalid_size]="Invalid size."
    MSG[wiz.invalid_choice]="Invalid choice, try again."

    # ── Prompts ──
    MSG[prompt.custom_swappiness]="Custom swappiness value (0-200): "
    MSG[prompt.custom_page_cluster]="Custom page-cluster value: "
    MSG[prompt.custom_watermark]="Custom watermark value (1-3000): "
    MSG[prompt.custom_cache_pressure]="Custom cache_pressure value (0-200): "
    MSG[prompt.zram_size]="ZRAM size (GiB): "

    # ── ZRAM algorithm ──
    MSG[zram.algo_title]="── ZRAM Compression Algorithm ──"
    MSG[zram.algo_zstd]="zstd      (ratio ~3:1, balanced speed & compression)"
    MSG[zram.algo_lz4]="lz4                      (ratio ~2.5:1, faster)"
    MSG[zram.algo_lzorle]="lzo-rle                  (ratio ~2.2:1, fastest)"
    MSG[zram.prompt]="Your choice [1-3, default 1]: "

    # ── Option labels & descriptions: swappiness ──
    MSG[opt.swp.1.label]="1. swappiness = 10   Conservative"
    MSG[opt.swp.1.desc]="Best for large-memory desktops (32GB+).\nAlmost no swap unless near OOM.\nSmoothest — all apps in RAM.\n\n!!! Memory-heavy tasks may OOM.\nNot for: VMs, compilation, AI."
    MSG[opt.swp.2.label]="2. swappiness = 60   Kernel default"
    MSG[opt.swp.2.desc]="General-purpose server default.\nStarts considering swap when\navailable memory drops below ~40%.\n\nPrefers dropping cache over swap —\nswap lags on desktop workloads.\nSafe but not proactive."
    MSG[opt.swp.3.label]="3. swappiness = 100  Equal priority"
    MSG[opt.swp.3.desc]="Reclaiming cache ≈ cost of swap.\nSwap is active but not overly aggressive.\n\nMay swap out cold pages during\ndaily use; brief latency when\nswitching back.\nSuitable for: light builds / VMs."
    MSG[opt.swp.4.label]="4. swappiness = 120  Aggressive"
    MSG[opt.swp.4.desc]="Prefers swap over dropping cache.\nEvicts cold pages early and\ncontinuously under memory load.\n\n~200MB-1GB cold data may reside\nin swap (not noticeable for\ncurrent tasks).\n\nUse case: builds / VMs /\ncontainers / data processing / AI."
    MSG[opt.swp.5.label]="5. swappiness = 150  Very aggressive"
    MSG[opt.swp.5.desc]="Heavily favors swap.\nAlmost never drops file cache.\n\nResponds instantly to memory\npressure; cache never lost.\n\nNot suitable for frequent\napp-switching desktop users."
    MSG[opt.swp.6.label]="6. swappiness = 200  Maximum"
    MSG[opt.swp.6.desc]="Only swap, never reclaim cache.\nOnly for 2-4GB RAM + fast swap.\n\nUse case: Raspberry Pi, old laptops,\nmemory-starved VPS.\nNot for general desktops."
    MSG[opt.swp.c.label]="c. Custom (0 ~ 200)"
    MSG[opt.swp.c.desc]="Enter an integer 0-200.\n0  = swap only when idle+file pages below high watermark\n60 = kernel default\n100= equal priority\n120= aggressive\n200= all swap"

    # ── Option labels & descriptions: page-cluster ──
    MSG[opt.pc.1.label]="1. page-cluster = 3  Default (32KB)"
    MSG[opt.pc.1.desc]="Default: 2^3 = 8 pages = 32KB.\nGood for HDD — small sequential\nwrites are more predictable.\n\nOn NVMe: only 32KB per I/O →\nexcessive IOPS, limits throughput.\n!!! Severely limits NVMe swap perf."
    MSG[opt.pc.2.label]="2. page-cluster = 4  (64KB)"
    MSG[opt.pc.2.desc]="2^4 = 16 pages = 64KB.\nDouble the default, still conservative.\nSuitable for SATA SSDs or mixed loads.\nLimited improvement on NVMe."
    MSG[opt.pc.3.label]="3. page-cluster = 5  (128KB)"
    MSG[opt.pc.3.desc]="2^5 = 32 pages = 128KB per readahead.\n4x throughput boost on NVMe,\nvirtually no latency penalty.\n\nLarge contiguous allocations\n(arrays, buffers, tensors) are\nphysically contiguous on swap —\nminimal waste. Sweet spot for\nNVMe SSD + swap."
    MSG[opt.pc.4.label]="4. page-cluster = 6  (256KB)"
    MSG[opt.pc.4.desc]="2^6 = 64 pages = 256KB.\nMore aggressive readahead.\nBest when swap data is known\nto be highly contiguous.\n\nRisk: fragmentation → pulling\nirrelevant pages → wasted bandwidth."
    MSG[opt.pc.c.label]="c. Custom"
    MSG[opt.pc.c.desc]="Enter any non-negative integer.\nPer unit: 2^N × 4KB.\n3=32KB  4=64KB  5=128KB  6=256KB"

    # ── Option labels & descriptions: watermark ──
    MSG[opt.wm.1.label]="1. watermark = 10    Default"
    MSG[opt.wm.1.desc]="Default gap = RAM × 0.1%.\n~21MB on a 21GB system.\n\nkswapd wakes only when memory\nis almost exhausted. Burst\nallocations breach min watermark\n→ direct reclaim (blocking, hurts perf).\n!!! kswapd lags under memory pressure."
    MSG[opt.wm.2.label]="2. watermark = 50    Earlier"
    MSG[opt.wm.2.desc]="Gap ~105MB (21GB system).\nkswapd starts working ~4x earlier.\n\nNegligible daily impact.\nModerate improvement for burst\nmemory allocations."
    MSG[opt.wm.3.label]="3. watermark = 100   Proactive"
    MSG[opt.wm.3.desc]="Gap ~210MB. Background swap begins\nwhile ~400MB+ free RAM remains.\n\nCost: ~100-200MB reserved buffer.\nNegligible with ample memory.\nCommonly used value for most\nmemory-pressure scenarios."
    MSG[opt.wm.4.label]="4. watermark = 200   Very early"
    MSG[opt.wm.4.desc]="Gap ~420MB. kswapd intervenes very early.\n\nSuitable for intense scenarios:\ncompilation + VMs + browser\nsimultaneously.\nCost: ~400MB reserved memory."
    MSG[opt.wm.5.label]="5. watermark = 500   Extreme"
    MSG[opt.wm.5.desc]="Gap ~1GB. Extremely early swap.\n\nSuitable for: tiny RAM + very fast swap.\nCost: ~1GB wasted as buffer.\nUsually unnecessary on\nmodern >= 16GB systems."
    MSG[opt.wm.c.label]="c. Custom (1 ~ 3000)"
    MSG[opt.wm.c.desc]="Enter an integer 1-3000.\nCapped at 30% of total RAM.\n10=default  100=commonly used\nHigher = kswapd wakes sooner."

    # ── Option labels & descriptions: cache_pressure ──
    MSG[opt.cp.1.label]="1. cache_press = 100  Default"
    MSG[opt.cp.1.desc]="Keep kernel default.\nNormal reclaim rate.\n\nMinimal impact on swap tuning.\nSafe choice — can't go wrong."
    MSG[opt.cp.2.label]="2. cache_press = 50   Slower"
    MSG[opt.cp.2.desc]="Halves reclaim speed.\nDentries/inodes live longer.\n\nBenefits: smoother file browsing,\nfaster find/grep/locate,\nless disk IO during builds, faster Git.\n\nCost: 200-500MB extra cache.\n!!! Don't set <10 — cache never reclaimed,\npushing app pages into swap instead."
    MSG[opt.cp.3.label]="3. cache_press = 10   Very slow"
    MSG[opt.cp.3.desc]="Extremely preserves cache.\n\nSuitable for file servers / heavy file IO.\nRisk: cache balloons to multiple GB,\nprematurely evicts anonymous pages.\nNot recommended for desktop use."
    MSG[opt.cp.c.label]="c. Custom (0 ~ 200)"
    MSG[opt.cp.c.desc]="0 = never reclaim (dangerous!)\n100 = normal speed\n200 = double speed\n\nLower → cache more stubborn →\nkernel prefers swap over reclaiming cache."

    # ── Option labels & descriptions: ZRAM ──
    MSG[opt.zram.1.label]="1. Skip ZRAM"
    MSG[opt.zram.1.desc]="Don't enable ZRAM.\nRely on sysctl tuning + existing disk swap.\nSufficient for most scenarios.\n\nYou can re-run this script later\nto enable ZRAM."
    MSG[opt.zram.2.label]="2. ram/4 (~5 GiB)    Conservative"
    MSG[opt.zram.2.desc]="~5GB ZRAM holds ~15GB compressed data.\nEntry-level choice.\n\nIf swap overflows ZRAM, it\nautomatically falls back to disk swap.\nLow memory footprint, safe."
    MSG[opt.zram.3.label]="3. ram/2 (~10 GiB)   Balanced"
    MSG[opt.zram.3.desc]="Up to 8GB ZRAM. Almost all daily\nswap completes in ultra-fast ZRAM.\nDisk swap serves only as last resort.\n\nZRAM memory auto-releases when\nno longer needed.\n\nSuitable for 16GB+ desktops with\ncompilation / VMs / data processing."
    MSG[opt.zram.4.label]="4. ram (~21 GiB)     Extreme"
    MSG[opt.zram.4.desc]="!!! Strongly discouraged !!!\nPhysical RAM filled by ZRAM →\nswap thrashing → terrible performance.\n\nOnly suitable for 2-4GB old devices,\nbetter than nothing."
    MSG[opt.zram.c.label]="c. Custom (GiB)"
    MSG[opt.zram.c.desc]="Enter ZRAM size in GiB.\n\nCommon range: ram/4 to ram/2.\nToo large = swap thrashing.\nzstd compression ratio ~3:1."
}

load_lang() {
    case "$LANG_CUR" in
        zh) load_lang_zh ;;
        *)  load_lang_en ;;
    esac
}

# ═══════════════════════════════ Package manager detection
detect_pkg_manager() {
    if command -v pacman &>/dev/null; then
        PKG_CHECK="pacman -Q"
        PKG_INSTALL="pacman -S --noconfirm"
        PKG_FAMILY="arch"
    elif command -v apt-get &>/dev/null; then
        PKG_CHECK="dpkg -s"
        PKG_INSTALL="apt-get install -y"
        PKG_FAMILY="debian"
    elif command -v dnf &>/dev/null; then
        PKG_CHECK="rpm -q"
        PKG_INSTALL="dnf install -y"
        PKG_FAMILY="fedora"
    elif command -v yum &>/dev/null; then
        PKG_CHECK="rpm -q"
        PKG_INSTALL="yum install -y"
        PKG_FAMILY="rhel"
    else
        PKG_FAMILY="unknown"
    fi
}

# ═══════════════════════════════ Terminal control
cursor_home()    { printf '\033[H'; }
cursor_goto()    { printf '\033[%d;%dH' "$1" "$2"; }
cursor_hide()    { printf '\033[?25l'; }
cursor_show()    { printf '\033[?25h'; }
clear_screen()   { printf '\033[2J\033[3J'; }
clear_to_eol()   { printf '\033[K'; }
clear_to_bot()   { printf '\033[J'; }
alt_screen()     { printf '\033[?1049h'; }
norm_screen()    { printf '\033[?1049l'; }
cleanup() { norm_screen; cursor_show; }
trap cleanup EXIT

# ═══════════════════════════════ Collect system info
gather_sysinfo() {
    KVER=$(uname -r)
    DISTRO=$(grep PRETTY_NAME /etc/os-release 2>/dev/null | cut -d= -f2 | tr -d '"' || echo "unknown")
    SWAPPINESS_CUR=$(sysctl -n vm.swappiness)
    PAGE_CLUSTER_CUR=$(sysctl -n vm.page-cluster)
    WATERMARK_CUR=$(sysctl -n vm.watermark_scale_factor)
    CACHE_PRESSURE_CUR=$(sysctl -n vm.vfs_cache_pressure)
    MIN_FREE_KB=$(sysctl -n vm.min_free_kbytes)
    MIN_FREE_MB=$(( MIN_FREE_KB / 1024 ))
    MEM_TOTAL=$(awk '/MemTotal/{printf "%.1f", $2/1024/1024}' /proc/meminfo)
    MEM_AVAIL=$(awk '/MemAvailable/{printf "%.1f", $2/1024/1024}' /proc/meminfo)
    SWAP_TOTAL_GB=$(awk '/SwapTotal/{printf "%.1f", $2/1024/1024}' /proc/meminfo)
    SWAP_FREE_GB=$(awk '/SwapFree/{printf "%.1f", $2/1024/1024}' /proc/meminfo)
    SWAP_USED_GB=$(awk "BEGIN{printf \"%.1f\", $SWAP_TOTAL_GB - $SWAP_FREE_GB}")
    SWAP_DEV=$(swapon --show --noheadings 2>/dev/null | awk 'NR==1{printf "%s(%s)",$1,$2}' || echo "无")
    [ -z "$SWAP_DEV" ] && SWAP_DEV="无"
    PRESSURE=$(cat /proc/pressure/memory 2>/dev/null | head -1 | awk '{print $1" "$2" "$3" "$4" "$5" "$6}' || echo "unavailable")
    ROOTFS=$(findmnt -T / -o SOURCE,FSTYPE 2>/dev/null | tail -1 | awk '{printf "%s[%s]",$1,$2}')
    [ -z "$ROOTFS" ] && ROOTFS="unknown"
    ROOT_FSTYPE=$(findmnt -T / -o FSTYPE -n 2>/dev/null)
    [ -z "$ROOT_FSTYPE" ] && ROOT_FSTYPE="unknown"
    ROOT_FREE_GB=$(df -BG / 2>/dev/null | awk 'NR==2{printf "%.0f", $4}' || echo "?")
    HAS_DISK_SWAP=0; HAS_ZRAM=0
    if swapon --show --noheadings 2>/dev/null | grep -qv zram; then HAS_DISK_SWAP=1; fi
    if zramctl --noheadings 2>/dev/null | grep -q .; then HAS_ZRAM=1; fi

    local pad; printf -v pad '%*s' 37 ' '
    SYSINFO_LINES=(
        "$(_F sys.title "$pad")"
        "$(_F sys.kernel "$KVER" "$DISTRO")"
        "$(_F sys.memory "$MEM_TOTAL" "$MEM_AVAIL")"
        "$(_F sys.swap "$SWAP_TOTAL_GB" "$SWAP_USED_GB" "$SWAP_DEV")"
        "$(_F sys.rootfs "$ROOTFS")"
        "$(_F sys.current "$SWAPPINESS_CUR" "$PAGE_CLUSTER_CUR" "$WATERMARK_CUR" "$CACHE_PRESSURE_CUR" "${MIN_FREE_MB}MB")"
        "$(_F sys.pressure "$PRESSURE")"
        "$(_T sys.bottom)"
    )
}

# ═══════════════════════════════ Draw helpers
draw_box() {
    local r=$1 c=$2 w=$3 h=$4 title="$5" color="${6:-$CYAN}"
    [ "$w" -lt 3 ] && return
    [ "$h" -lt 2 ] && return
    local i
    cursor_goto $r $c
    printf "${color}┌%s┐${NC}" "$(printf '%.s─' $(seq 1 $((w-2))) 2>/dev/null)"
    if [ -n "$title" ]; then
        cursor_goto $r $((c+2))
        printf "${color} ${title} ${NC}"
    fi
    for ((i=1; i<h-1; i++)); do
        cursor_goto $((r+i)) $c; printf "${color}│${NC}"
        cursor_goto $((r+i)) $((c+w-1)); printf "${color}│${NC}"
    done
    cursor_goto $((r+h-1)) $c
    printf "${color}└%s┘${NC}" "$(printf '%.s─' $(seq 1 $((w-2))) 2>/dev/null)"
}

draw_row() {
    local r=$1 c=$2 w=$3 text="$4" hl="$5"
    local pad=$(( w - ${#text} - 2 )); [ $pad -lt 0 ] && pad=0
    cursor_goto $r $c
    if [ "$hl" = "1" ]; then
        printf "${REV}${WHITE} %s%*s ${NC}" "$text" $pad ""
    else
        printf "${GREEN} %s${NC}%*s" "$text" $pad ""
    fi
}

read_key() {
    local key; IFS= read -rsn1 key 2>/dev/null || true
    if [[ $key == $'\033' ]]; then
        local x; IFS= read -rsn2 -t 0.1 x 2>/dev/null || true
        key+="$x"
    fi
    echo "$key"
}

# ═══════════════════════════════ TUI Page Engine
tui_page() {
    local page_title="$1" page_subtitle="$2"; shift 2
    local opt_labels=() opt_descs=()
    while [ $# -gt 0 ]; do opt_labels+=("$1"); opt_descs+=("$2"); shift 2; done

    local num_opts=${#opt_labels[@]} selected=0 key
    (( num_opts == 0 )) && { REPLY_VAL=0; return 0; }
    local tw th
    tw=$(tput cols 2>/dev/null || echo 90)
    th=$(tput lines 2>/dev/null || echo 26)
    tw=${tw:-90}; th=${th:-26}
    [ "$tw" -lt 90 ] 2>/dev/null && tw=90
    [ "$th" -lt 26 ] 2>/dev/null && th=26

    local lw=28; local rw=$(( tw - lw - 1 )); local rx=$(( lw + 1 ))

    # ── Build explanation text from MSG catalog ──
    local expl_lines=() expl_key="expl.${page_title}"
    local count="${MSG[${expl_key}.count]:-0}"
    for ((i=1; i<=count; i++)); do
        expl_lines+=("${MSG[${expl_key}.${i}]}")
    done

    while true; do
        cursor_home; clear_to_bot

        # ═══ LEFT PANE: options ═══
        local lr=2; local lh=$(( num_opts + 2 ))
        draw_box $lr 1 $lw $((lh+2)) "$page_subtitle"
        for ((i=0; i<num_opts; i++)); do
            local hl=0; [ $i -eq $selected ] && hl=1
            draw_row $((lr+1+i)) 1 $lw "${opt_labels[$i]}" $hl
        done
        cursor_goto $((lr+lh+1)) 2; printf "${DIM}$(_T nav.hint)${NC}"

        # ═══ RIGHT TOP: parameter explanation ═══
        local rt=2
        for ((i=0; i<${#expl_lines[@]}; i++)); do
            cursor_goto $((rt+i)) $rx; printf "%s" "${expl_lines[$i]}"
        done

        # ═══ RIGHT MID: option description ═══
        local rm=$((rt + ${#expl_lines[@]} + 1)); local mh=10
        draw_box $rm $rx $rw $mh "${opt_labels[$selected]}"
        local desc; printf -v desc '%b' "${opt_descs[$selected]}"
        local line_num=0
        while IFS= read -r dline && [ $line_num -lt $((mh-2)) ]; do
            cursor_goto $((rm+1+line_num)) $((rx+1))
            printf "%-$((rw-2))s" "$dline"
            ((line_num++))
        done <<< "$desc"

        # ═══ RIGHT BOTTOM: system info ═══
        local rb=$((rm + mh))
        cursor_goto $rb $rx
        [ -n "${CHOICES_SUMMARY:-}" ] && printf "${DIM}$(_T misc.selected)%s${NC}" "$CHOICES_SUMMARY"
        local si=$((rb+1))
        for ((i=0; i<${#SYSINFO_LINES[@]} && si+i<th; i++)); do
            cursor_goto $((si+i)) $rx; printf "%s" "${SYSINFO_LINES[$i]}"
        done

        cursor_goto $th $tw; key=$(read_key)
        case "$key" in
            $'\033[A'|k) selected=$(( (selected-1+num_opts) % num_opts ));;
            $'\033[B'|j) selected=$(( (selected+1) % num_opts ));;
            ''|$'\033[C'|l) REPLY_VAL=$selected; return 0;;
            q|Q) return 1;;
        esac
    done
}

# ═══════════════════════════════ Summary page
show_summary_page() {
    local old_sw=$(sysctl -n vm.swappiness) old_pc=$(sysctl -n vm.page-cluster)
    local old_wm=$(sysctl -n vm.watermark_scale_factor) old_cp=$(sysctl -n vm.vfs_cache_pressure)
    local key selected=0 tw th
    tw=$(tput cols 2>/dev/null || echo 80); tw=${tw:-80}
    th=$(tput lines 2>/dev/null || echo 24); th=${th:-24}

    local zram_info
    if [ "$ENABLE_ZRAM" != "0" ]; then
        zram_info="$(_F sum.zram_enabled "$ZRAM_ALGO")"
    else
        zram_info="$(_T sum.zram_disabled)"
    fi

    local apply_desc; printf -v apply_desc '%b' "$(_F sum.apply_desc "$old_sw" "$SWAPPINESS" "$old_pc" "$PAGE_CLUSTER" "$old_wm" "$WATERMARK" "$old_cp" "$CACHE_PRESSURE" "$zram_info")"

    local opts=("$(_T sum.apply_btn)" "$(_T sum.cancel_btn)")
    local descs=("$apply_desc" "$(_T sum.cancel_desc)")

    while true; do
        cursor_home; clear_to_bot

        cursor_goto 1 1
        printf "${CYAN}╔══════════════════════════════════════════════════════════════╗${NC}"
        cursor_goto 2 1
        printf "${CYAN}║${NC}          ${WHITE}$(_T sum.title)${NC}                         ${CYAN}║${NC}"
        cursor_goto 3 1
        printf "${CYAN}╚══════════════════════════════════════════════════════════════╝${NC}"

        local r=5
        cursor_goto $r 2; printf "${CYAN}$(_T sum.changes)${NC}"; r=6
        cursor_goto $r 4; printf "%-26s ${YELLOW}%s${NC} ${DIM}→${NC} ${GREEN}%s${NC}" "vm.swappiness" "$old_sw" "$SWAPPINESS"; r=7
        cursor_goto $r 4; printf "%-26s ${YELLOW}%s${NC} ${DIM}→${NC} ${GREEN}%s${NC}" "vm.page-cluster" "$old_pc" "$PAGE_CLUSTER"; r=8
        cursor_goto $r 4; printf "%-26s ${YELLOW}%s${NC} ${DIM}→${NC} ${GREEN}%s${NC}" "vm.watermark_scale_factor" "$old_wm" "$WATERMARK"; r=9
        cursor_goto $r 4; printf "%-26s ${YELLOW}%s${NC} ${DIM}→${NC} ${GREEN}%s${NC}" "vm.vfs_cache_pressure" "$old_cp" "$CACHE_PRESSURE"; r=10
        if [ "$ENABLE_ZRAM" != "0" ]; then
            cursor_goto $r 4; printf "%-26s ${DIM}$(_T sum.none)${NC} ${DIM}→${NC} ${GREEN}%s (%s)${NC}" "ZRAM" "$ZRAM_SIZE" "$ZRAM_ALGO"
        else
            cursor_goto $r 4; printf "%-26s ${DIM}$(_T sum.zram_skip)${NC}" "ZRAM"
        fi

        r=12; cursor_goto $r 2; printf "${CYAN}$(_T sum.effects)${NC}"; r=13
        cursor_goto $r 4; printf "$(_T sum.effect_kswapd)"; r=14
        if [ "$PAGE_CLUSTER" -gt 3 ]; then
            cursor_goto $r 4; printf "$(_F sum.effect_throughput "$(( 1 << (PAGE_CLUSTER-3) ))")"
        fi; r=15
        [ "$ENABLE_ZRAM" != "0" ] && { cursor_goto $r 4; printf "$(_T sum.effect_zram)"; }

        r=17; cursor_goto $r 2; printf "${YELLOW}$(_T sum.prompt)${NC}"; r=18
        [ $selected -eq 0 ] && cursor_goto $r 2 && printf "${REV}${GREEN} >>> $(_T sum.apply_btn) ${NC}" || cursor_goto $r 2 && printf "     $(_T sum.apply_btn)"; r=19
        [ $selected -eq 1 ] && cursor_goto $r 2 && printf "${REV}${RED} >>> $(_T sum.cancel_btn) ${NC}" || cursor_goto $r 2 && printf "     $(_T sum.cancel_btn)"

        r=21; cursor_goto $r 2; printf "${DIM}$(_T sum.rollback)${NC}"

        local si=23
        for ((i=0; i<${#SYSINFO_LINES[@]} && si+i<th-2; i++)); do
            cursor_goto $((si+i)) 2; printf "%s" "${SYSINFO_LINES[$i]}"
        done

        cursor_goto $th $tw; key=$(read_key)
        case "$key" in
            $'\033[A'|k) selected=$(( (selected-1+2) % 2 ));;
            $'\033[B'|j) selected=$(( (selected+1) % 2 ));;
            ''|$'\033[C'|l) REPLY_VAL=$selected; return 0;;
            q|Q) REPLY_VAL=1; return 0;;
        esac
    done
}

# ═══════════════════════════════ Apply changes
apply_changes() {
    clear_screen; cursor_home
    printf "${GREEN}$(_T act.applying)${NC}\n\n"
    sudo sysctl -q vm.swappiness="$SWAPPINESS" vm.page-cluster="$PAGE_CLUSTER" vm.watermark_scale_factor="$WATERMARK" vm.vfs_cache_pressure="$CACHE_PRESSURE"
    printf "  ${GREEN}✓${NC} $(_T act.sysctl_done)\n"
    sudo tee /etc/sysctl.d/99-swap.conf > /dev/null << EOF
# Swap/memory tuning — $(_F act.config_comment "$(date '+%Y-%m-%d %H:%M')")
vm.swappiness=${SWAPPINESS}
vm.page-cluster=${PAGE_CLUSTER}
vm.watermark_scale_factor=${WATERMARK}
vm.vfs_cache_pressure=${CACHE_PRESSURE}
EOF
    printf "  ${GREEN}✓${NC} $(_T act.config_written)\n"
    if [ "$ENABLE_ZRAM" != "0" ]; then
        case "$PKG_FAMILY" in
            arch|debian|fedora|rhel)
                $PKG_CHECK zram-generator &>/dev/null || sudo $PKG_INSTALL zram-generator ;;
            *)
                printf "  ${YELLOW}⚠${NC} $(_T act.pkg_unknown)\n" ;;
        esac
        sudo tee /etc/systemd/zram-generator.conf > /dev/null << EOF
[zram0]
zram-size = ${ZRAM_SIZE}
compression-algorithm = ${ZRAM_ALGO}
EOF
        sudo systemctl daemon-reload
        sudo systemctl restart systemd-zram-setup@zram0.service 2>/dev/null || sudo systemctl start systemd-zram-setup@zram0.service
        printf "  ${GREEN}✓${NC} $(_T act.zram_started)\n"
    fi
    printf "\n${CYAN}$(_T act.final_params)${NC}\n"
    printf "  %-28s = ${GREEN}%s${NC}\n" "vm.swappiness" "$(sysctl -n vm.swappiness)"
    printf "  %-28s = ${GREEN}%s${NC}\n" "vm.page-cluster" "$(sysctl -n vm.page-cluster)"
    printf "  %-28s = ${GREEN}%s${NC}\n" "vm.watermark_scale_factor" "$(sysctl -n vm.watermark_scale_factor)"
    printf "  %-28s = ${GREEN}%s${NC}\n" "vm.vfs_cache_pressure" "$(sysctl -n vm.vfs_cache_pressure)"
    printf "\n${CYAN}$(_T act.swap_devices)${NC}\n"; swapon --show 2>/dev/null
    printf "\n${GREEN}$(_T act.all_done)${NC}\n"
}

# ═══════════════════════════════ Swap file creation
create_swapfile() {
    local target="/swap/swapfile" size_mb="$1"
    local fs_type="$ROOT_FSTYPE"

    printf "\n${CYAN}$(_T swap.creating)${NC}\n"
    printf "  $(_F swap.info "$target" "$size_mb" "$fs_type")\n\n"

    case "$fs_type" in
        zfs)
            printf "${RED}$(_T swap.zfs_unsupported)${NC}\n"; return 1 ;;
        btrfs)
            printf "  ${DIM}$(_T swap.btrfs_cow)${NC}\n"
            mkdir -p "$(dirname "$target")" 2>/dev/null
            touch "$target" 2>/dev/null
            chattr +C "$target" 2>/dev/null || { printf "${RED}$(_T swap.chattr_fail)${NC}\n"; }
            printf "  $(_T swap.writing)\n"
            dd if=/dev/zero of="$target" bs=1M count="$size_mb" status=progress ;;
        *)
            mkdir -p "$(dirname "$target")" 2>/dev/null
            printf "  $(_T swap.writing)\n"
            dd if=/dev/zero of="$target" bs=1M count="$size_mb" status=progress ;;
    esac

    if [ ! -f "$target" ]; then printf "${RED}$(_T swap.create_fail)${NC}\n"; return 1; fi

    chmod 600 "$target"
    printf "  mkswap..." && mkswap "$target" > /dev/null 2>&1 && printf " ${GREEN}OK${NC}\n" || { printf "${RED}$(_T swap.fail)${NC}\n"; return 1; }
    printf "  swapon..." && swapon "$target" > /dev/null 2>&1 && printf " ${GREEN}OK${NC}\n" || { printf "${RED}$(_T swap.fail)${NC}\n"; return 1; }

    if ! grep -q "$target" /etc/fstab 2>/dev/null; then
        echo "$target none swap defaults 0 0" | sudo tee -a /etc/fstab > /dev/null
        printf "  ${GREEN}✓${NC} $(_T swap.fstab_written)\n"
    fi
    printf "\n${GREEN}$(_T swap.done)${NC}\n\n"
    return 0
}

# ═══════════════════════════════ Swap creation wizard (no TUI — runs before alt_screen)
show_swap_wizard() {
    local suggest_mb=$(( ${MEM_TOTAL%.*} < 8000 ? ${MEM_TOTAL%.*} * 1024 : 8192 ))
    local free_gb="$ROOT_FREE_GB"

    printf "${CYAN}╔══════════════════════════════════════════════════════════════╗${NC}\n"
    printf "${CYAN}║${NC}     ${YELLOW}$(_T wiz.no_swap)${NC}                                         ${CYAN}║${NC}\n"
    printf "${CYAN}║${NC}                                                              ${CYAN}║${NC}\n"
    printf "${CYAN}║${NC}  $(_T wiz.no_swap_desc)   ${CYAN}║${NC}\n"
    printf "${CYAN}║${NC}  $(_F wiz.info "$ROOT_FSTYPE" "$free_gb" "$suggest_mb")${CYAN}║${NC}\n"
    printf "${CYAN}║${NC}                                                              ${CYAN}║${NC}\n"
    printf "${CYAN}╠══════════════════════════════════════════════════════════════╣${NC}\n"

    if [ "$ROOT_FSTYPE" = "zfs" ]; then
        printf "${CYAN}║${NC}  ${DIM}$(_T wiz.opt1_zfs)${NC}                      ${CYAN}║${NC}\n"
    else
        printf "${CYAN}║${NC}  ${GREEN}$(_F wiz.opt1 "$(( suggest_mb / 200 > 0 ? suggest_mb / 200 : 1 ))")${NC}                           ${CYAN}║${NC}\n"
    fi
    printf "${CYAN}║${NC}  ${GREEN}$(_T wiz.opt2)${NC}                    ${CYAN}║${NC}\n"
    printf "${CYAN}║${NC}  ${GREEN}$(_T wiz.opt3)${NC}                                     ${CYAN}║${NC}\n"
    printf "${CYAN}║${NC}  ${GREEN}$(_T wiz.opt4)${NC}            ${CYAN}║${NC}\n"
    printf "${CYAN}║${NC}  ${GREEN}$(_T wiz.opt_custom)${NC}                                    ${CYAN}║${NC}\n"
    printf "${CYAN}║${NC}  ${GREEN}$(_T wiz.opt_quit)${NC}                                                      ${CYAN}║${NC}\n"
    printf "${CYAN}╚══════════════════════════════════════════════════════════════╝${NC}\n\n"

    while true; do
        printf "${YELLOW}$(_T wiz.prompt)${NC}"; read -r choice
        case "$choice" in
            1)
                if [ "$ROOT_FSTYPE" = "zfs" ]; then
                    printf "${RED}$(_T wiz.zfs_retry)${NC}\n"
                    continue
                fi
                create_swapfile "$suggest_mb" && return 0
                printf "${RED}$(_T wiz.create_fail)${NC}\n"
                ;;
            2) ENABLE_ZRAM=1; ZRAM_SIZE="min(ram / 2, 8192)"; ZRAM_ALGO="zstd"; return 0 ;;
            3)
                if [ "$ROOT_FSTYPE" = "zfs" ]; then
                    printf "${RED}$(_T wiz.zfs_zram_only)${NC}\n"
                else
                    create_swapfile "$suggest_mb" || { printf "${RED}$(_T wiz.swap_fail_zram)${NC}\n"; }
                fi
                ENABLE_ZRAM=1; ZRAM_SIZE="min(ram / 2, 8192)"; ZRAM_ALGO="zstd"; return 0 ;;
            4)
                printf "${YELLOW}$(_T wiz.skip_msg)${NC}\n"
                printf "${DIM}$(_T wiz.skip_note)${NC}\n\n"
                return 0 ;;
            c|C)
                printf "${YELLOW}$(_T wiz.custom_prompt)${NC}"; read -r custom_mb
                if [[ "$custom_mb" =~ ^[0-9]+$ ]] && [ "$custom_mb" -gt 0 ]; then
                    create_swapfile "$custom_mb" && return 0
                else
                    printf "${RED}$(_T wiz.invalid_size)${NC}\n"
                fi ;;
            q|Q) cleanup; exit 0 ;;
            *) printf "${RED}$(_T wiz.invalid_choice)${NC}\n" ;;
        esac
    done
}

# ═══════════════════════════════ Main
main() {
    # ── Parse CLI args ──
    for arg in "$@"; do
        case "$arg" in
            --lang=zh|--lang=en)
                TUNE_SWAP_LANG="${arg#*=}"
                ;;
            --lang=*)
                printf "${RED}Invalid language: %s${NC}\n" "${arg#*=}"
                echo "Usage: $0 [--lang=zh|en]"
                exit 1
                ;;
            --help|-h)
                echo "Usage: $0 [--lang=zh|en]"
                echo ""
                echo "  --lang=zh|en   Set display language (default: auto-detect from \$LANG)"
                echo "                 or set TUNE_SWAP_LANG=zh|en environment variable."
                echo "  --help, -h     Show this help"
                exit 0
                ;;
        esac
    done

    # ── Init i18n ──
    detect_lang
    load_lang

    # ── 权限检查 ──
    if ! sudo -n true 2>/dev/null; then
        printf "${YELLOW}$(_T misc.sudo_warn)${NC}\n"
        sleep 1
    fi

    detect_pkg_manager
    ENABLE_ZRAM=0
    gather_sysinfo

    # ── 前置检测：无 swap 时弹出创建向导 ──
    local ZRAM_PRESET=0
    if [ "$HAS_DISK_SWAP" = "0" ] && [ "$HAS_ZRAM" = "0" ]; then
        show_swap_wizard
        [ "$ENABLE_ZRAM" = "1" ] && ZRAM_PRESET=1
        gather_sysinfo
    fi

    alt_screen; cursor_hide; clear_screen

    local CHOICES_SUMMARY=""

    # ── Step 1: swappiness ──
    tui_page "vm.swappiness" "$(_F step.subtitle 1 5)" \
        "$(_T opt.swp.1.label)"  "$(_T opt.swp.1.desc)" \
        "$(_T opt.swp.2.label)"  "$(_T opt.swp.2.desc)" \
        "$(_T opt.swp.3.label)"  "$(_T opt.swp.3.desc)" \
        "$(_T opt.swp.4.label)"  "$(_T opt.swp.4.desc)" \
        "$(_T opt.swp.5.label)"  "$(_T opt.swp.5.desc)" \
        "$(_T opt.swp.6.label)"  "$(_T opt.swp.6.desc)" \
        "$(_T opt.swp.c.label)"  "$(_T opt.swp.c.desc)"
    local rc=$?; [ $rc -eq 1 ] && { cleanup; exit 0; }
    local SW_VALS=(10 60 100 120 150 200 0)
    if [ "$REPLY_VAL" -eq 6 ]; then printf "${YELLOW}$(_T prompt.custom_swappiness)${NC}"; read -r cv; SWAPPINESS=$cv
    else SWAPPINESS=${SW_VALS[$REPLY_VAL]}; fi
    CHOICES_SUMMARY="sw=$SWAPPINESS"

    # ── Step 2: page-cluster ──
    tui_page "vm.page-cluster" "$(_F step.subtitle 2 5)" \
        "$(_T opt.pc.1.label)"  "$(_T opt.pc.1.desc)" \
        "$(_T opt.pc.2.label)"  "$(_T opt.pc.2.desc)" \
        "$(_T opt.pc.3.label)"  "$(_T opt.pc.3.desc)" \
        "$(_T opt.pc.4.label)"  "$(_T opt.pc.4.desc)" \
        "$(_T opt.pc.c.label)"  "$(_T opt.pc.c.desc)"
    rc=$?; [ $rc -eq 1 ] && { cleanup; exit 0; }
    local PC_VALS=(3 4 5 6 0)
    if [ "$REPLY_VAL" -eq 4 ]; then printf "${YELLOW}$(_T prompt.custom_page_cluster)${NC}"; read -r cv; PAGE_CLUSTER=$cv
    else PAGE_CLUSTER=${PC_VALS[$REPLY_VAL]}; fi
    CHOICES_SUMMARY="$CHOICES_SUMMARY  pc=$PAGE_CLUSTER"

    # ── Step 3: watermark ──
    tui_page "vm.watermark_scale_factor" "$(_F step.subtitle 3 5)" \
        "$(_T opt.wm.1.label)"  "$(_T opt.wm.1.desc)" \
        "$(_T opt.wm.2.label)"  "$(_T opt.wm.2.desc)" \
        "$(_T opt.wm.3.label)"  "$(_T opt.wm.3.desc)" \
        "$(_T opt.wm.4.label)"  "$(_T opt.wm.4.desc)" \
        "$(_T opt.wm.5.label)"  "$(_T opt.wm.5.desc)" \
        "$(_T opt.wm.c.label)"  "$(_T opt.wm.c.desc)"
    rc=$?; [ $rc -eq 1 ] && { cleanup; exit 0; }
    local WM_VALS=(10 50 100 200 500 0)
    if [ "$REPLY_VAL" -eq 5 ]; then printf "${YELLOW}$(_T prompt.custom_watermark)${NC}"; read -r cv; WATERMARK=$cv
    else WATERMARK=${WM_VALS[$REPLY_VAL]}; fi
    CHOICES_SUMMARY="$CHOICES_SUMMARY  wm=$WATERMARK"

    # ── Step 4: cache pressure ──
    tui_page "vm.vfs_cache_pressure" "$(_F step.subtitle_opt 4 5)" \
        "$(_T opt.cp.1.label)"  "$(_T opt.cp.1.desc)" \
        "$(_T opt.cp.2.label)"  "$(_T opt.cp.2.desc)" \
        "$(_T opt.cp.3.label)"  "$(_T opt.cp.3.desc)" \
        "$(_T opt.cp.c.label)"  "$(_T opt.cp.c.desc)"
    rc=$?; [ $rc -eq 1 ] && { cleanup; exit 0; }
    local CP_VALS=(100 50 10 0)
    if [ "$REPLY_VAL" -eq 3 ]; then printf "${YELLOW}$(_T prompt.custom_cache_pressure)${NC}"; read -r cv; CACHE_PRESSURE=$cv
    else CACHE_PRESSURE=${CP_VALS[$REPLY_VAL]}; fi
    CHOICES_SUMMARY="$CHOICES_SUMMARY  cp=$CACHE_PRESSURE"

    # ── Step 5: ZRAM ──
    if [ "$ZRAM_PRESET" = "1" ]; then
        CHOICES_SUMMARY="$CHOICES_SUMMARY  zram=yes($ZRAM_ALGO)"
    else
    tui_page "ZRAM" "$(_F step.subtitle 5 5)" \
        "$(_T opt.zram.1.label)"  "$(_T opt.zram.1.desc)" \
        "$(_T opt.zram.2.label)"  "$(_T opt.zram.2.desc)" \
        "$(_T opt.zram.3.label)"  "$(_T opt.zram.3.desc)" \
        "$(_T opt.zram.4.label)"  "$(_T opt.zram.4.desc)" \
        "$(_T opt.zram.c.label)"  "$(_T opt.zram.c.desc)"
    rc=$?; [ $rc -eq 1 ] && { cleanup; exit 0; }
    case "$REPLY_VAL" in
        0) ENABLE_ZRAM=0;;
        1) ENABLE_ZRAM=1; ZRAM_SIZE="min(ram / 4, 4096)";;
        2) ENABLE_ZRAM=1; ZRAM_SIZE="min(ram / 2, 8192)";;
        3) ENABLE_ZRAM=1; ZRAM_SIZE="ram";;
        4) ENABLE_ZRAM=1; printf "${YELLOW}$(_T prompt.zram_size)${NC}"; read -r cv; ZRAM_SIZE="$(( cv * 1024 ))";;
    esac

    if [ "$ENABLE_ZRAM" != "0" ]; then
        clear_screen; cursor_home
        printf "${CYAN}$(_T zram.algo_title)${NC}\n\n"
        printf "  ${GREEN}1${NC}. $(_T zram.algo_zstd)\n"
        printf "  ${GREEN}2${NC}. $(_T zram.algo_lz4)\n"
        printf "  ${GREEN}3${NC}. $(_T zram.algo_lzorle)\n\n"
        printf "${YELLOW}$(_T zram.prompt)${NC}"; read -r ac; ac=${ac:-1}
        case "$ac" in 2) ZRAM_ALGO="lz4";; 3) ZRAM_ALGO="lzo-rle";; *) ZRAM_ALGO="zstd";; esac
        CHOICES_SUMMARY="$CHOICES_SUMMARY  zram=yes($ZRAM_ALGO)"
    else
        CHOICES_SUMMARY="$CHOICES_SUMMARY  zram=no"
    fi
    fi  # ZRAM_PRESET

    # ── Summary ──
    show_summary_page
    if [ "$REPLY_VAL" -eq 0 ]; then apply_changes
    else clear_screen; cursor_home; printf "${YELLOW}$(_T misc.cancelled)${NC}\n"; fi
}

main "$@"