# -*- coding: utf-8 -*-
"""探针 3：enable_thinking=false 对比（质量/延迟/小 max_tokens 风险）"""
import json, time, urllib.request

BASE = "http://127.0.0.1:8765"


def post(path, body, timeout=900):
    req = urllib.request.Request(
        BASE + path,
        data=json.dumps(body, ensure_ascii=False).encode("utf-8"),
        headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.loads(r.read().decode("utf-8"))


def chat(messages, max_tokens=512, thinking=None):
    body = {"messages": messages, "max_tokens": max_tokens,
            "temperature": 0.7, "top_p": 0.9, "cache_prompt": True}
    if thinking is not None:
        body["chat_template_kwargs"] = {"enable_thinking": thinking}
    t0 = time.time()
    d = post("/v1/chat/completions", body)
    dt = time.time() - t0
    m = d["choices"][0]["message"]
    u = d.get("usage") or {}
    tim = d.get("timings") or {}
    tps = tim.get("predicted_per_second") or 0
    return ((m.get("content") or "").strip(),
            (m.get("reasoning_content") or "").strip(),
            u.get("completion_tokens"), round(dt, 1), round(float(tps), 1))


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

print("=== P5: enable_thinking=false ===")
try:
    c, rc, tok, dt, tps = chat([{"role": "user", "content": "从1数到5，只输出数字，用空格分隔。"}],
                                64, thinking=False)
    print("P5-1 计数 nothink | tokens=%s wall=%ss %s tok/s | %r" % (tok, dt, tps, c))
except Exception as e:
    print("chat_template_kwargs 不被支持：", e)
    raise SystemExit(1)

u3 = "（我找了个靠窗的位置坐下，看着外面的街道发呆）\n\n" + TI
c3, rc3, tok3, dt3, tps3 = chat([
    {"role": "system", "content": SYS2},
    {"role": "assistant", "content": FIRST},
    {"role": "user", "content": u3},
], 320, thinking=False)
print("P5-2 叙事 nothink | tokens=%s wall=%ss %s tok/s | reasoning=%r" % (tok3, dt3, tps3, rc3[:60]))
print("  content: %s" % c3)

msgs = [
    {"role": "system", "content": SYS2},
    {"role": "assistant", "content": FIRST},
    {"role": "user", "content": u3},
    {"role": "assistant", "content": c3},
    {"role": "user", "content": "其实我今天失业了。\n\n" + TI},
]
c4, rc4, tok4, dt4, tps4 = chat(msgs, 320, thinking=False)
print("P5-3 追问 nothink | tokens=%s wall=%ss %s tok/s | reasoning=%r" % (tok4, dt4, tps4, rc4[:60]))
print("  content: %s" % c4)

print()
print("=== P6: nothink + 小 max_tokens（对照 T0 空回复现象） ===")
c, rc, tok, dt, tps = chat([{"role": "user", "content": "店里有什么吃的吗"}], 48, thinking=False)
print("P6 max_tokens=48 | tokens=%s | %r" % (tok, c))
print()
print("### DONE")
