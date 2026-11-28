# -*- coding: utf-8 -*-
"""探针 2：MiniCPM5-heretic 的推理输出形态 + 放宽上限重测 + 叙事质量"""
import json, urllib.request, struct, re

GGUF = r"D:\Documents\Desktop\MiniCPM5-2B-heretic-Q6_K.gguf"
BASE = "http://127.0.0.1:8765"


def dump_template():
    f = open(GGUF, "rb")
    def rd(fmt):
        return struct.unpack("<" + fmt, f.read(struct.calcsize("<" + fmt)))[0]
    assert f.read(4) == b"GGUF"
    rd("I"); rd("Q"); nk = rd("Q")
    def rstr():
        n = rd("Q"); return f.read(n).decode("utf-8", "replace")
    PRIM = {0: ("B", 1), 1: ("b", 1), 2: ("H", 2), 3: ("h", 2), 4: ("I", 4),
            5: ("i", 4), 6: ("f", 4), 7: ("?", 1), 10: ("Q", 8), 11: ("q", 8), 12: ("d", 8)}
    def rval(t):
        if t == 8:
            return rstr()
        if t == 9:
            et = rd("I"); n = rd("Q")
            if et == 8:
                return [rstr() for _ in range(n)]
            if et in PRIM:
                fm, sz = PRIM[et]
                return [struct.unpack("<" + fm, f.read(sz))[0] for _ in range(n)]
            raise ValueError(et)
        if t in PRIM:
            fm, sz = PRIM[t]
            return struct.unpack("<" + fm, f.read(sz))[0]
        raise ValueError(t)
    for _ in range(nk):
        key = rstr(); t = rd("I"); val = rval(t)
        if key in ("tokenizer.chat_template", "chat_template"):
            return val
    return None


tpl = dump_template()
print("=== chat template length:", len(tpl) if tpl else None)
if tpl:
    hits = [ln.strip()[:220] for ln in tpl.replace("\r", "").split("\n")
            if re.search(r"think|reason", ln, re.I)]
    for ln in hits:
        print("TPL>", ln)
    if not hits:
        print("(template 无 think/reason 字样)")
    print("--- template tail (last 900 chars) ---")
    print(tpl[-900:])
print()


def post(path, body, timeout=900):
    req = urllib.request.Request(
        BASE + path,
        data=json.dumps(body, ensure_ascii=False).encode("utf-8"),
        headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.loads(r.read().decode("utf-8"))


def chat(messages, max_tokens=512):
    d = post("/v1/chat/completions",
             {"messages": messages, "max_tokens": max_tokens,
              "temperature": 0.7, "top_p": 0.9, "cache_prompt": True})
    m = d["choices"][0]["message"]
    u = d.get("usage") or {}
    return ((m.get("content") or "").strip(),
            (m.get("reasoning_content") or "").strip(),
            d["choices"][0].get("finish_reason"),
            u.get("completion_tokens"))


print("=== P1: 计数（max_tokens 512） ===")
c, rc, fin, tok = chat([{"role": "user", "content": "从1数到5，只输出数字，用空格分隔。"}])
print("finish=%s tokens=%s" % (fin, tok))
print("reasoning[:260]: %s" % (rc[:260] if rc else "(none)"))
print("content: %s" % (c if c else "(empty)"))
print()

print("=== P2: 数学（max_tokens 512） ===")
c, rc, fin, tok = chat([{"role": "user", "content": "小明有3个苹果，给了小红1个，又买了2个，现在有几个？只回答数字。"}])
print("finish=%s tokens=%s" % (fin, tok))
print("reasoning[:260]: %s" % (rc[:260] if rc else "(none)"))
print("content: %s" % (c if c else "(empty)"))
print()

SYS2 = ("你是「晓夜」。身份：姓名：晓夜 年龄：24 身份：24 小时便利店「夜灯」的夜班店员（22:00 - 06:00） "
        "外貌：及肩黑发，挽成松散的低马尾；常年戴着店里发的藏青色围裙，围裙口袋里塞着一支快没墨的圆珠笔；"
        "眼下有淡淡的青黑，但笑起来眼睛会弯成月…。性格：温柔、克制、细心到有点过度。她表达关心的方式是「做事」"
        "而不是「说话」——给你热便当、把椅子擦干净、记得你不吃香菜。她从不…。场景：深夜的城市边缘，「夜灯」"
        "便利店亮着刺眼的白光。玻璃门外是空荡的街道和迟迟不来的一班公交。店里只有 {{user}} 与晓…。"
        "说话口吻：贴合上述性格，短句口语化，不用第三人称旁白。"
        "禁止：不要复述设定；不要续写用户或其他角色的故事；不要另起场景或替用户做决定。")

FIRST = ("叮铃——自动门的提示音响起来，带着外面湿冷的夜气。\n\n"
         "晓夜从收银台后面抬起头，手里还捏着刚补完货的价签。她愣了一下，随即眼睛弯起来：\n\n"
         "「……又是你。」\n\n"
         "她把价签放下，用只有在这个点才会露出的、稍微松懈一点的语气说：\n\n"
         "「外面很冷吧？关东煮刚换的汤底，白萝卜应该已经入味了。要不要……先暖和一下再挑别的？」")

TI = ("直接回应用户这句话。只写角色此刻的回应，不要复述角色设定，"
      "不要另起场景，不要续写其他角色的故事，不要代替用户行动。")

print("=== P3: 叙事质量（精简管线 + 动作输入） ===")
u3 = "（我找了个靠窗的位置坐下，看着外面的街道发呆）\n\n" + TI
c, rc, fin, tok = chat([
    {"role": "system", "content": SYS2},
    {"role": "assistant", "content": FIRST},
    {"role": "user", "content": u3},
])
print("finish=%s tokens=%s" % (fin, tok))
print("reasoning[:200]: %s" % (rc[:200] if rc else "(none)"))
print("content: %s" % c)
print()

print("=== P4: 追问一轮（同会话，测记忆与连贯） ===")
msgs = [
    {"role": "system", "content": SYS2},
    {"role": "assistant", "content": FIRST},
    {"role": "user", "content": u3},
    {"role": "assistant", "content": c},
    {"role": "user", "content": "其实我今天失业了。\n\n" + TI},
]
c4, rc4, fin4, tok4 = chat(msgs)
print("finish=%s tokens=%s" % (fin4, tok4))
print("reasoning[:200]: %s" % (rc4[:200] if rc4 else "(none)"))
print("content: %s" % c4)
print()
print("### DONE")
