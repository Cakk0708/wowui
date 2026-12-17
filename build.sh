#!/bin/bash
# 默认交互选择一个插件，使用 --all 才批量打包全部插件。
set -euo pipefail

fail() {
    printf '打包失败：%s\n' "$*" >&2
    exit 1
}

if [[ ${1:-} == --help || ${1:-} == -h ]]; then
    printf '%s\n' '用法：' \
        '  ./build.sh                  从列表选择一个插件' \
        '  ./build.sh ForeverWandX     按目录名打包，可指定多个' \
        '  ./build.sh --all            打包所有插件到 dist/'
    exit 0
fi

root=$(cd "$(dirname "$0")" && pwd -P)
cd "$root/projects"
for tool in zip unzip; do
    command -v "$tool" >/dev/null || fail "找不到 $tool"
done

if (( $# == 0 )) || [[ $1 == --all ]]; then
    (( $# <= 1 )) || fail "--all 不能与插件名混用"
    addons=()
    shopt -s nullglob
    for dir in */; do
        name=${dir%/}
        [[ $name != __MACOSX && ! -L $name && -f "$name/$name.toc" ]] || continue
        addons+=("$name")
    done
    (( ${#addons[@]} > 0 )) || fail "projects 下没有找到包含同名 .toc 的插件目录"

    if (( $# == 1 )); then
        set -- "${addons[@]}"
    else
        printf '请选择要打包的插件：\n'
        for i in "${!addons[@]}"; do
            printf '  %d) %s\n' "$((i + 1))" "${addons[i]}"
        done
        while true; do
            printf '输入编号（q 退出）：'
            read -r choice || { printf '\n'; exit 0; }
            [[ $choice == q || $choice == Q ]] && exit 0
            for i in "${!addons[@]}"; do
                if [[ $choice == "$((i + 1))" ]]; then
                    set -- "${addons[i]}"
                    break 2
                fi
            done
            printf '编号无效，请输入 1 到 %d 之间的整数。\n' "${#addons[@]}"
        done
    fi
fi

mkdir -p "$root/dist"
work=$(mktemp -d "$root/dist/.build.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
export COPYFILE_DISABLE=1

for addon in "$@"; do
    [[ $addon =~ ^[A-Za-z0-9_][A-Za-z0-9_-]*$ && -d $addon && ! -L $addon ]] || fail "无效插件目录 $addon"
    toc="$addon/$addon.toc"
    [[ -f $toc ]] || fail "缺少 $toc"
    version=$(awk '/^##[[:space:]]*Version[[:space:]]*:/ {
        sub(/^[^:]*:[[:space:]]*[vV]?/, "")
        sub(/[[:space:]]+$/, "")
        print
        exit
    }' "$toc")
    [[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+([-+][A-Za-z0-9._+-]+)?$ ]] || fail "$toc 版本号缺失或格式错误"

    # 只收录普通文件，避免递归到符号链接或打入本地开发文件。
    find "$addon" \( -name '.*' -o -name __MACOSX -o -name tests -o -name '*.zip' \) -prune \
        -o -type f -print | LC_ALL=C sort > "$work/files"

    archive="$addon-v$version.zip"
    # 每次从空包开始，防止同版本重新打包时残留已删除的文件。
    zip -q -X -MM "$work/$archive" -@ < "$work/files"
    unzip -tqq "$work/$archive"
    unzip -Z1 "$work/$archive" > "$work/entries"
    cmp -s "$work/files" "$work/entries" || fail "$archive 内容与文件清单不一致"

    # 检查游戏加载入口及 TOC 中的相对路径，兼容 Windows 换行和路径分隔符。
    printf '%s\n' "$addon.toc" README.md > "$work/required"
    awk '{ sub(/^[[:space:]]+/, ""); sub(/[[:space:]]+$/, ""); gsub(/\\/, "/") }
         NF && !/^#/ { print }' "$toc" >> "$work/required"
    while IFS= read -r file; do
        grep -Fqx "$addon/$file" "$work/entries" || fail "$archive 缺少 $addon/$file"
    done < "$work/required"

    mv -f "$work/$archive" "$root/dist/$archive"
    printf '已验证并生成 dist/%s\n' "$archive"
done
