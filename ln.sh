#!/bin/bash

set -euo pipefail

SOURCE="/Users/cakk/Project/wowui/projects"
TARGET="/Applications/World of Warcraft/_forever_/Interface/AddOns"

# 检查源目录
if [[ ! -d "$SOURCE" ]]; then
    echo "❌ 源目录不存在: $SOURCE"
    exit 1
fi

# 创建目标目录
mkdir -p "$TARGET"

# 遍历所有一级子目录
for dir in "$SOURCE"/*; do
    [[ -d "$dir" ]] || continue

    name="$(basename "$dir")"
    link="$TARGET/$name"

    if [[ -L "$link" ]]; then
        if [[ "$(readlink "$link")" == "$dir" ]]; then
            echo "⏭️ 已存在: $name"
            continue
        fi

        # 删除旧的软链接
        unlink "$link"
    elif [[ -e "$link" ]]; then
        # 避免覆盖真实文件或目录
        echo "⚠️ 目标已存在且不是软链接，跳过: $name"
        continue
    fi

    # 创建软链接
    ln -s "$dir" "$link"

    echo "✅ 链接成功: $name"
done

echo "🎉 插件链接处理完成"