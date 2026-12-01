"""把霞鹜 975 圆体（OFL 1.1）精简成常用字，改名 PopRound，放进 packages/pop_ui/fonts/。

收的字：GB2312 的符号区和一级常用汉字（3755 个）、常用标点和符号，加上两个 App 和共用包 Dart 代码里出现的所有字。
OFL 里“霞鹜”“LXGW”“Source”等是保留名，改过（精简）的字体不能再用这些名字，所以改名 PopRound。
界面里加了不在一级字表里的字以后要重跑（pop_ui 的测试会提醒）：

    python3 packages/pop_ui/tool/subset_font.py <下载的字体目录> packages/pop_ui/fonts .

下载：https://github.com/lxgw/975Yuan/releases ，要 LXGW975YuanSC-400W.ttf 和 LXGW975YuanSC-700W.ttf
"""
import pathlib, re, sys
from fontTools import subset
from fontTools.ttLib import TTFont

src_dir, out_dir, repo = map(pathlib.Path, sys.argv[1:4])
chars = set()
# GB2312：符号区（A1–A9 行）和一级常用汉字（B0–D7 行，3755 个）；二级汉字少见，界面里用到的下面单独加
for hi in list(range(0xA1, 0xAA)) + list(range(0xB0, 0xD8)):
    for lo in range(0xA1, 0xFF):
        try:
            chars.add(bytes([hi, lo]).decode('gb2312'))
        except UnicodeDecodeError:
            pass
chars.update(chr(c) for c in range(0x20, 0x7F))
for a, b in [(0x2010, 0x205E), (0x3000, 0x303F), (0xFF00, 0xFFEF), (0x2190, 0x21FF), (0x2100, 0x214F), (0x00A0, 0x00FF), (0x2460, 0x24FF), (0x25A0, 0x25FF), (0x2600, 0x26FF)]:
    chars.update(chr(c) for c in range(a, b + 1))
# 两个 App 和共用包的 Dart 代码里出现的字（界面文字、台词）
for p in list(repo.glob('apps/*/lib/**/*.dart')) + list(repo.glob('packages/*/lib/**/*.dart')):
    chars.update(ch for ch in p.read_text(encoding='utf-8') if ord(ch) > 0x7F)
text = ''.join(sorted(chars))
print('chars', len(text))
covered = set()

for weight, style, out in [('400W', 'Regular', 'PopRound-Regular.ttf'), ('700W', 'Bold', 'PopRound-Bold.ttf')]:
    font = TTFont(src_dir / f'LXGW975YuanSC-{weight}.ttf')
    opts = subset.Options()
    opts.layout_features = ['*']
    opts.name_IDs = ['*']
    opts.name_languages = ['*']
    opts.hinting = False
    opts.notdef_outline = True
    sub = subset.Subsetter(opts)
    sub.populate(text=text)
    sub.subset(font)
    cmap = font.getBestCmap()
    name = font['name']
    # 改名：家族名 PopRound；去掉带保留名的名字（中文名、PostScript 名），保留版权和许可声明（0、13、14）
    keep = {0, 13, 14}
    name.names = [r for r in name.names if r.nameID in keep]
    for nid, value in [(1, 'PopRound'), (2, style), (3, f'PopRound {style}; subset of LXGW 975 Yuan SC {weight} 26.207'),
                       (4, f'PopRound {style}'), (5, 'Version 26.207'), (6, f'PopRound-{style}'), (16, 'PopRound'), (17, style)]:
        if nid == 3:
            value = f'PopRound {style} 26.207'
        name.setName(value, nid, 3, 1, 0x409)
        name.setName(value, nid, 1, 0, 0)
    font['OS/2'].usWeightClass = 400 if style == 'Regular' else 700
    font.save(out_dir / out)
    print(out, (out_dir / out).stat().st_size, 'glyphs', len(cmap))
    covered = {chr(c) for c in cmap if c > 0x7F}

# 覆盖了哪些非 ASCII 字：pop_ui 的测试拿它对一遍界面里用到的字
(out_dir / 'PopRound-chars.txt').write_text(''.join(sorted(covered)), encoding='utf-8')
# 界面里用到、但原字体本来就没有的字（比如 ▾）：手机自带的字体顶上，测试不报
ui_chars = set()
for p in list(repo.glob('apps/*/lib/**/*.dart')) + list(repo.glob('packages/*/lib/**/*.dart')):
    ui_chars.update(ch for ch in p.read_text(encoding='utf-8') if ord(ch) > 0x7F)
(out_dir / 'PopRound-fallback.txt').write_text(''.join(sorted(ui_chars - covered)), encoding='utf-8')
