#!/usr/bin/env bash
# Unified GitHub Release title/body generator for the Sultan, Sultan17 and
# GKI kernel lines. One template, per-line parameters via environment:
#
#   TITLE_PREFIX          e.g. "Pixel 7 · Sultan 6.1.145"
#   RELEASE_DATE          e.g. 2026-12-17 (defaults to today, UTC)
#   TAG                   release tag, e.g. 261217-sultan (unchanged scheme)
#   DEVICE_ROW            markdown for the device row
#   KERNEL_BASE           markdown for the kernel base row
#   KSU_DISPLAY           markdown for the KernelSU row
#   SUSFS_DISPLAY         markdown for the SuSFS row
#   TOOLCHAIN_DISPLAY     plain text compiler description
#   BUILD_TIME            e.g. "2026-12-17 05:27 UTC"
#   EXTRA_ROWS            optional extra markdown table rows (one per line)
#   UPSTREAM_PATCH_COMMIT xxksu_susfs_patch commit (optional)
#   PATCH11_SHA256        optional, shown with the commit above
#   PATCH51_SHA256        optional, shown with the commit above
#   PATCH51_LABEL         e.g. "Patch 51 (Sultan) sha256"
#   MISSING_VARIANTS      space-separated labels of variants that failed
#   RUN_URL               Actions run URL for this build (optional)
#   ZIP_DIR               directory holding the release .zip files
#   TITLE_OUT             file to write the release title to
#   BODY_OUT              file to write the release notes to
set -euo pipefail

RELEASE_DATE="${RELEASE_DATE:-$(date -u +%F)}"
MISSING_VARIANTS="${MISSING_VARIANTS:-}"; MISSING_VARIANTS="${MISSING_VARIANTS# }"
ZIP_DIR="${ZIP_DIR:-.}"
TITLE_OUT="${TITLE_OUT:-release_title.txt}"
BODY_OUT="${BODY_OUT:-release_body.md}"

# Title: device · line + kernel version · date. The tag scheme
# (YYMMDD-<line>) is unchanged so same-day clobber and existing links
# keep working; the date in the title makes the release list scannable.
PARTIAL_SUFFIX=""
[ -n "$MISSING_VARIANTS" ] && PARTIAL_SUFFIX=" (Partial)"
printf '%s · %s%s\n' "${TITLE_PREFIX:?TITLE_PREFIX is required}" "$RELEASE_DATE" "$PARTIAL_SUFFIX" > "$TITLE_OUT"

variant_note() {
  # $1 = hook (manual|lsm|other), $2 = susfs (yes|no)
  case "$1:$2" in
    manual:yes) echo "最高隐藏性，推荐" ;;
    manual:no)  echo "标准 root，无 SuSFS" ;;
    lsm:yes)    echo "Hookless + SuSFS" ;;
    lsm:no)     echo "标准 Hookless root，无 SuSFS" ;;
    *)          echo "—" ;;
  esac
}

{
  echo "## ${TITLE_PREFIX}"
  echo ""
  echo "${DEVICE_ROW} · AnyKernel3 刷机包 · ${RELEASE_DATE}"
  echo ""

  if [ -n "${MISSING_VARIANTS:-}" ]; then
    echo "> ⚠️ **Partial release / 部分变体缺失**：以下变体构建失败，未包含在本 Release 中：${MISSING_VARIANTS}。"
    echo ""
  fi

  echo "### 📦 变体一览"
  echo ""
  echo "| 文件 | Hook | SuSFS | 说明 |"
  echo "| :--- | :--- | :--- | :--- |"
  found=0
  while IFS= read -r zip; do
    name="$(basename "$zip")"
    case "$name" in
      vmlinux-*|System.map-*) continue ;;
    esac
    found=1
    case "$name" in
      *-manual-*) hook="manual" ;;
      *-lsm-*)    hook="lsm" ;;
      *)          hook="—" ;;
    esac
    case "$name" in
      *SUSFS*) susfs="✅" ; susfs_key="yes" ;;
      *)       susfs="—"  ; susfs_key="no" ;;
    esac
    echo "| \`${name}\` | ${hook} | ${susfs} | $(variant_note "$hook" "$susfs_key") |"
  done <<EOF
$(find "$ZIP_DIR" -maxdepth 2 -name '*.zip' -type f | sort)
EOF
  if [ "$found" -eq 0 ]; then
    echo "| （无） | — | — | 本次构建未产出刷机包 |"
  fi
  echo ""
  echo "- **manual**：KSU hooks 直接内联进内核 security 函数；**lsm**：LSM security hooks + BL trampoline，Hookless。"
  echo "- 带 **SUSFS** 的变体集成 SuSFS 隐藏；不带的是干净 KernelSU。"
  echo ""

  echo "### 🔧 构建信息"
  echo ""
  echo "| 项目 | 详情 |"
  echo "| :--- | :--- |"
  echo "| **设备** | ${DEVICE_ROW} |"
  echo "| **内核** | ${KERNEL_BASE} |"
  echo "| **KernelSU** | ${KSU_DISPLAY} |"
  echo "| **SuSFS** | ${SUSFS_DISPLAY} |"
  echo "| **编译器** | \`${TOOLCHAIN_DISPLAY}\` |"
  echo "| **构建时间** | \`${BUILD_TIME}\` |"
  if [ -n "${EXTRA_ROWS:-}" ]; then
    printf '%s\n' "$EXTRA_ROWS"
  fi
  if [ -n "${RUN_URL:-}" ]; then
    echo "| **构建日志** | [Actions run](${RUN_URL}) |"
  fi
  echo ""

  if [ -n "${UPSTREAM_PATCH_COMMIT:-}" ]; then
    echo "<details>"
    echo "<summary>🧩 上游补丁版本（xxksu_susfs_patch）</summary>"
    echo ""
    echo "| 项目 | 值 |"
    echo "| :--- | :--- |"
    echo "| **xxksu_susfs_patch** | \`${UPSTREAM_PATCH_COMMIT}\` |"
    if [ -n "${PATCH11_SHA256:-}" ]; then
      echo "| **Patch 11 sha256** | \`${PATCH11_SHA256}\` |"
    fi
    if [ -n "${PATCH51_SHA256:-}" ]; then
      echo "| **${PATCH51_LABEL:-Patch 51 sha256}** | \`${PATCH51_SHA256}\` |"
    fi
    echo ""
    echo "</details>"
    echo ""
  fi

  echo "<details>"
  echo "<summary>🔐 文件校验（SHA-256）</summary>"
  echo ""
  echo '```'
  (cd "$ZIP_DIR" && find . -maxdepth 2 -name '*.zip' -type f | sort | while IFS= read -r f; do sha256sum "$f"; done | sed 's| \./|  |')
  echo '```'
  echo ""
  echo "</details>"
  echo ""
  echo "### ⚡ 刷入说明"
  echo ""
  echo "1. 下载与你需求匹配的变体 zip（不确定就选 \`manual-SUSFS\`）。"
  echo "2. 用 Kernel Flasher / Horizon Kernel Flasher，或自定义 Recovery（TWRP）刷入 AnyKernel3 包。"
  echo "3. 刷前备份 boot/vendor_boot 等相关分区；同日重跑构建会覆盖本 Release 资产（tag \`${TAG:-}\` 不变）。"
  echo ""
  echo "> ⚠️ 刷入自定义内核有风险，请自行备份并确认机型/系统版本匹配，后果自负。"
} > "$BODY_OUT"
