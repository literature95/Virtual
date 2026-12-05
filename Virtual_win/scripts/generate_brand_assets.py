"""
Generate official brand visual assets for Virtual across Flutter and Windows Electron/Inno Setup.
Uses the official App brand logo (folded gradient ribbon mark + squircle).
"""

import os
import shutil
from PIL import Image, ImageDraw, ImageFont

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
WIN_ROOT_DIR = os.path.dirname(SCRIPT_DIR)
ROOT_DIR = os.path.dirname(WIN_ROOT_DIR)

SOURCE_BRAND_MARK = os.path.join(ROOT_DIR, "Virtual_web", "public", "brand-mark-v2.png")
SOURCE_GRAD_ASSET = os.path.join(ROOT_DIR, "Virtual_web", "src", "assets", "app_icon_grad.png")

def create_squircle_icon(size=512):
    mark = Image.open(SOURCE_BRAND_MARK).convert("RGBA")
    
    # In Android app_icon (192x192), mark is ~130x161
    target_h = int(size * 0.8385)
    target_w = int(mark.width * (target_h / mark.height))
    mark_resized = mark.resize((target_w, target_h), Image.Resampling.LANCZOS)
    
    # 2x supersampling for smooth antialiasing
    ss = 2
    canvas_size = size * ss
    mask = Image.new("L", (canvas_size, canvas_size), 0)
    draw = ImageDraw.Draw(mask)
    
    radius = int(canvas_size * 0.22)
    draw.rounded_rectangle((0, 0, canvas_size - 1, canvas_size - 1), radius=radius, fill=255)
    mask = mask.resize((size, size), Image.Resampling.LANCZOS)
    
    # Dark squircle background (#0E0E0E) matching Android App icon
    bg = Image.new("RGBA", (size, size), (14, 14, 14, 255))
    x = (size - target_w) // 2
    y = (size - target_h) // 2
    bg.paste(mark_resized, (x, y), mark_resized)
    
    icon = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    icon.paste(bg, (0, 0), mask)
    return icon

def generate_ico(base_icon, out_path):
    sizes = [(16, 16), (20, 20), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)]
    base_icon.save(out_path, format="ICO", sizes=sizes)
    print(f"[ICO] Generated multi-size ICO: {out_path}")

def generate_wizard_large(base_icon, out_path):
    width, height = 164, 314
    bmp = Image.new("RGB", (width, height), (18, 19, 26))
    draw = ImageDraw.Draw(bmp)
    
    # Subtle dark gradient background #12131A -> #221634
    for y in range(height):
        ratio = y / float(height)
        r = int(18 + (34 - 18) * ratio)
        g = int(19 + (22 - 19) * ratio)
        b = int(26 + (52 - 26) * ratio)
        draw.line([(0, y), (width, y)], fill=(r, g, b))
        
    # Draw app icon (76x76)
    logo_sz = 76
    logo = base_icon.resize((logo_sz, logo_sz), Image.Resampling.LANCZOS)
    logo_x = (width - logo_sz) // 2
    logo_y = 56
    bmp.paste(logo, (logo_x, logo_y), logo)
    
    # Draw App Title
    try:
        font_title = ImageFont.truetype("msyh.ttc", 16)
        font_sub = ImageFont.truetype("msyh.ttc", 10)
    except Exception:
        font_title = ImageFont.load_default()
        font_sub = ImageFont.load_default()
        
    draw.text((width // 2, logo_y + logo_sz + 20), "Virtual", font=font_title, fill=(255, 255, 255), anchor="mm")
    draw.text((width // 2, logo_y + logo_sz + 42), "桌面智能交互体验", font=font_sub, fill=(170, 160, 200), anchor="mm")
    
    bmp.save(out_path, "BMP")
    print(f"[BMP] Generated wizard large: {out_path}")

def generate_wizard_small(base_icon, out_path):
    width, height = 55, 55
    bmp = Image.new("RGB", (width, height), (245, 246, 250))
    
    logo_sz = 42
    logo = base_icon.resize((logo_sz, logo_sz), Image.Resampling.LANCZOS)
    logo_x = (width - logo_sz) // 2
    logo_y = (height - logo_sz) // 2
    bmp.paste(logo, (logo_x, logo_y), logo)
    
    bmp.save(out_path, "BMP")
    print(f"[BMP] Generated wizard small: {out_path}")

def main():
    print(">> Generating official App brand visual assets...")
    
    # 1. Restore official transparent mark
    app_grad_target = os.path.join(ROOT_DIR, "Virtual_app", "assets", "images", "app_icon_grad.png")
    app_icon_target = os.path.join(ROOT_DIR, "Virtual_app", "assets", "images", "app_icon.png")
    shutil.copyfile(SOURCE_GRAD_ASSET, app_grad_target)
    shutil.copyfile(SOURCE_GRAD_ASSET, app_icon_target)
    print(f"[PNG] Restored transparent brand mark: {app_grad_target}")
    
    # 2. Generate 512x512 official App squircle icon
    icon512 = create_squircle_icon(512)
    app_square_target = os.path.join(ROOT_DIR, "Virtual_app", "assets", "images", "app_icon_square.png")
    win_icon_target = os.path.join(WIN_ROOT_DIR, "src", "icon.png")
    
    icon512.save(app_square_target, "PNG")
    icon512.save(win_icon_target, "PNG")
    print(f"[PNG] Saved squircle app icon: {app_square_target}")
    print(f"[PNG] Saved squircle app icon: {win_icon_target}")
    
    # 3. Generate multi-size ICO for Windows
    win_ico = os.path.join(WIN_ROOT_DIR, "installer", "app_icon.ico")
    app_ico = os.path.join(ROOT_DIR, "Virtual_app", "windows", "runner", "resources", "app_icon.ico")
    generate_ico(icon512, win_ico)
    generate_ico(icon512, app_ico)
    
    # 4. Generate Inno Setup wizard bitmaps
    wizard_large = os.path.join(WIN_ROOT_DIR, "installer", "wizard_large.bmp")
    wizard_small = os.path.join(WIN_ROOT_DIR, "installer", "wizard_small.bmp")
    generate_wizard_large(icon512, wizard_large)
    generate_wizard_small(icon512, wizard_small)
    
    print(">> All official brand visual assets successfully generated!")

if __name__ == "__main__":
    main()
