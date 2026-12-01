#!/usr/bin/env python3
"""
generate_thumbnails.py - 批量生成 WebP 缩略图与高清压缩图
保持原图不变，为每个 PNG/JPG 额外生成:
- <base_name>.thumb.webp (宽最大 400px，供卡片列表使用，约 15KB~35KB)
- <base_name>.webp (宽最大 1200px，供详情模态框使用，约 100KB~200KB)
同时为防止不同客户端追加后缀，若 <fname>.thumb.webp 与 <base_name>.thumb.webp 不同，创建软链接。
"""

import os
import sys
from PIL import Image

def process_directory(dir_path):
    if not os.path.isdir(dir_path):
        print(f"Directory not found: {dir_path}")
        return

    print(f"\nProcessing directory: {dir_path}")
    files = [f for f in os.listdir(dir_path) if not f.endswith('.webp')]
    
    total_orig_size = 0
    total_thumb_size = 0
    total_webp_size = 0
    processed_count = 0

    for fname in sorted(files):
        ext = os.path.splitext(fname)[1].lower()
        if ext not in ('.png', '.jpg', '.jpeg'):
            continue

        src_path = os.path.join(dir_path, fname)
        base_name = os.path.splitext(fname)[0]
        thumb_name = f"{base_name}.thumb.webp"
        webp_name = f"{base_name}.webp"
        
        thumb_path = os.path.join(dir_path, thumb_name)
        webp_path = os.path.join(dir_path, webp_name)

        orig_size = os.path.getsize(src_path)
        total_orig_size += orig_size

        try:
            with Image.open(src_path) as img:
                # 保持 RGBA 或 RGB
                if img.mode not in ('RGB', 'RGBA'):
                    img = img.convert('RGBA' if 'transparency' in img.info or img.mode == 'P' else 'RGB')

                # 1. 生成缩略图 (max width 400px)
                w, h = img.size
                thumb_w = min(w, 400)
                thumb_h = max(1, int(h * (thumb_w / w)))
                thumb_img = img.resize((thumb_w, thumb_h), Image.Resampling.LANCZOS)
                thumb_img.save(thumb_path, 'WEBP', quality=80, method=6)
                thumb_size = os.path.getsize(thumb_path)
                total_thumb_size += thumb_size

                # 兼容 link: <fname>.thumb.webp -> <base_name>.thumb.webp
                alt_thumb = os.path.join(dir_path, f"{fname}.thumb.webp")
                if not os.path.exists(alt_thumb):
                    try:
                        os.symlink(thumb_name, alt_thumb)
                    except Exception:
                        pass

                # 2. 生成高清优化图 (max width 1200px)
                full_w = min(w, 1200)
                full_h = max(1, int(h * (full_w / w)))
                if full_w < w:
                    full_img = img.resize((full_w, full_h), Image.Resampling.LANCZOS)
                else:
                    full_img = img
                full_img.save(webp_path, 'WEBP', quality=85, method=4)
                webp_size = os.path.getsize(webp_path)
                total_webp_size += webp_size

                processed_count += 1
                print(f"[{processed_count:02d}] {fname} ({orig_size/1024:7.1f} KB) -> thumb: {thumb_size/1024:5.1f} KB | webp: {webp_size/1024:6.1f} KB")

        except Exception as e:
            print(f"Error processing {fname}: {e}", file=sys.stderr)

    print("\nSummary for " + dir_path + ":")
    print(f"Total processed:  {processed_count} files")
    print(f"Original total:   {total_orig_size / (1024*1024):.2f} MB")
    print(f"Thumbnails total: {total_thumb_size / (1024*1024):.2f} MB ({(total_thumb_size/total_orig_size)*100 if total_orig_size else 0:.1f}%)")
    print(f"WebP full total:  {total_webp_size / (1024*1024):.2f} MB ({(total_webp_size/total_orig_size)*100 if total_orig_size else 0:.1f}%)")

if __name__ == '__main__':
    dirs = [
        "/opt/virtual/Virtual_background/public/uploads",
        "/opt/virtual/Virtual_background/public/avatars"
    ]
    for d in dirs:
        process_directory(d)
