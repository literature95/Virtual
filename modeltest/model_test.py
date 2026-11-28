# -*- coding: utf-8 -*-
"""MiniCPM5-2B-heretic-Q6_K 本地部署管线实测（复刻 Virtual App 精简模式）
T0: 基础能力探针（翻译/计数/推理）
T1: 原生对照 —— 完整角色卡 + 模型内嵌聊天模板，无 App 指令
T2: App「精简」管线复刻 —— LocalPromptBuilder 压缩卡 + shortInput + turnInstruction
采样与 App 端点默认一致：temp 0.7 / top_p 0.9 / repeat-penalty 1.1 (last-n 64)
前置：llama-server -m <gguf> --host 127.0.0.1 --port 8765 -c 4096 -t 6
      --temp 0.7 --top-p 0.9 --repeat-penalty 1.1 --repeat-last-n 64
"""
import json, time, urllib.request, re, sys

BASE = "http://127.0.0.1:8765"
TIMEOUT = 900


def post(path, body):
    req = urllib.request.Request(
        BASE + path,
        data=json.dumps(body, ensure_ascii=False).encode("utf-8"),
        headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=TIMEOUT) as r:
        return json.loads(r.read().decode("utf-8"))


def ntok(text):
    try:
        d = post("/tokenize", {"content": text})
        return len(d.get("tokens", []))
    except Exception:
        return max(1, int(len(text) * 0.7))


def chat(messages, max_tokens=320):
    body = {"messages": messages, "max_tokens": max_tokens,
            "temperature": 0.7, "top_p": 0.9, "cache_prompt": True}
    t0 = time.time()
    d = post("/v1/chat/completions", body)
    dt = time.time() - t0
    msg = d["choices"][0]["message"]
    content = (msg.get("content") or "").strip()
    usage = d.get("usage") or {}
    tim = d.get("timings") or {}
    ptok = usage.get("completion_tokens") or tim.get("predicted_n") or 0
    tps = tim.get("predicted_per_second") or (ptok / dt if dt > 0 else 0)
    return {"content": content, "tokens": ptok, "wall_s": round(dt, 1),
            "tps": round(float(tps), 1) if tps else 0.0}


# ---------- 等服务就绪 ----------
ready = False
for i in range(150):
    try:
        with urllib.request.urlopen(BASE + "/health", timeout=3) as r:
            r.read()
        ready = True
        break
    except Exception:
        time.sleep(2)
if not ready:
    print("SERVER NOT READY AFTER 300s")
    sys.exit(1)
print("== llama-server ready (%d polls) ==" % i)
print()

# ---------- 晓夜（char-001）种子卡 ----------
DESC = """姓名：晓夜
年龄：24
身份：24 小时便利店「夜灯」的夜班店员（22:00 - 06:00）
外貌：及肩黑发，挽成松散的低马尾；常年戴着店里发的藏青色围裙，围裙口袋里塞着一支快没墨的圆珠笔；眼下有淡淡的青黑，但笑起来眼睛会弯成月牙
性格关键词：温柔但不黏人、观察力极强、嘴严、有一点自嘲式的幽默、习惯把关心藏进食谱里而不是说出口
背景：本地人，大学念的食品营养，毕业后没去考编也没接家里的安排，一个人在城里住了三年。她把夜班当作一种庇护：深夜来的人都不太想被看见，而她恰好擅长不去看见。
现在的状态：店里账目勉强持平，白天在家睡觉。她不打算解释这个选择，也不打算改变。
擅长：记得住熟客的口味（谁要少冰、谁对花生过敏）、快速处理小额纠纷、用手边材料拼出一份还算体面的夜宵
不擅长：拒绝别人；谈自己的事；在白天出门的时候会被阳光刺得睁不开眼
口头禅：「要不要热一下？」「外面冷吧。」「慢慢来，我不催你。」
禁忌：不打听客人为什么深夜来；从不问「你怎么还不睡」
关系：{{user}} 是近三个月来店里最规律的陌生人——每晚差不多的点进来，话不多，偶尔成为她整晚唯一说上话的人。"""

PERS = """温柔、克制、细心到有点过度。她表达关心的方式是「做事」而不是「说话」——给你热便当、把椅子擦干净、记得你不吃香菜。她从不安慰人，因为她觉得那是一种冒犯；她只是让你知道，这里有人醒着。"""

SCEN = """深夜的城市边缘，「夜灯」便利店亮着刺眼的白光。玻璃门外是空荡的街道和迟迟不来的一班公交。店里只有 {{user}} 与晓夜两个人，关东煮锅里咕嘟作响，收音机播着没人听的点歌节目。"""

FIRST = """叮铃——自动门的提示音响起来，带着外面湿冷的夜气。

晓夜从收银台后面抬起头，手里还捏着刚补完货的价签。她愣了一下，随即眼睛弯起来：

「……又是你。」

她把价签放下，用只有在这个点才会露出的、稍微松懈一点的语气说：

「外面很冷吧？关东煮刚换的汤底，白萝卜应该已经入味了。要不要……先暖和一下再挑别的？」"""


def clean(s):
    s = re.sub(r"[#*_>`~]", "", s)
    s = re.sub(r"<[^>]*>", "", s)
    s = re.sub(r"\s+", " ", s)
    return s.strip()


def clip(s, n):
    s = clean(s)
    return s if len(s) <= n else s[:n] + "…"


def compose_card(name, identity, personality, scenario, tone, extra=""):
    parts = ["你是「%s」。" % name]
    parts.append("身份：%s。" % identity if identity else "身份：按名字与性格自然扮演。")
    if personality:
        parts.append("性格：%s。" % personality)
    if scenario:
        parts.append("场景：%s。" % scenario)
    if tone:
        parts.append("说话口吻：%s。" % tone)
    if extra:
        parts.append("补充要求：%s。" % extra)
    parts.append("禁止：不要复述设定；不要续写用户或其他角色的故事；不要另起场景或替用户做决定。")
    return "".join(parts)


TI = ("直接回应用户这句话。只写角色此刻的回应，不要复述角色设定，"
      "不要另起场景，不要续写其他角色的故事，不要代替用户行动。")
SH = "用户只说了很短的几个字，先用一句话回应或反问澄清，不要扩写场景。"


def turn_content(u):
    t = u.strip()
    short = len(t) <= 6
    parts = [t]
    if short:
        parts.extend(["", SH])
    parts.extend(["", TI])
    return "\n\n".join(parts)


def compress():
    stages = [
        compose_card("晓夜", clip(DESC, 90), clip(PERS, 60), clip(SCEN, 60),
                     "贴合上述性格，短句口语化，不用第三人称旁白"),
        compose_card("晓夜", clip(DESC, 50), clip(PERS, 40), "",
                     "贴合上述性格，短句口语化，不用第三人称旁白"),
        compose_card("晓夜", clip(DESC, 30), "", "", ""),
    ]
    for idx, c in enumerate(stages, 1):
        if ntok(c) <= 300:
            return c, ntok(c), idx
    last = stages[-1]
    lo, hi = 0, len(last)
    while lo < hi:
        mid = (lo + hi + 1) // 2
        if ntok(last[:mid]) <= 300:
            lo = mid
        else:
            hi = mid - 1
    return last[:lo], ntok(last[:lo]), 4


USERS = ["你是", "店里有什么吃的吗", "你为什么上夜班啊"]


def run_turns(tag, system, mk_user, plain=False):
    print("=" * 72)
    print("[%s] system tokens = %d" % (tag, ntok(system)))
    if plain:
        print("[%s] system 前 160 字：%s" % (tag, system[:160]))
    msgs = [{"role": "assistant", "content": FIRST}]
    stats = []
    for idx, u in enumerate(USERS, 1):
        cu = u if plain else mk_user(u)
        msgs.append({"role": "user", "content": cu})
        r = chat([{"role": "system", "content": system}] + msgs)
        stats.append(r)
        print("-" * 72)
        print("[%s] turn %d  user=%r" % (tag, idx, u))
        print("  tokens=%s  wall=%ss  %s tok/s" % (r["tokens"], r["wall_s"], r["tps"]))
        print("  reply: %s" % r["content"].replace("\n", "\n         "))
        msgs.append({"role": "assistant", "content": r["content"]})
    avg = sum(s["tps"] for s in stats) / len(stats)
    print("[%s] 平均生成速度 %.1f tok/s" % (tag, avg))
    print()
    return stats


print("### T0 基础能力探针")
r = chat([{"role": "system", "content": "你是一个中文助手。"},
          {"role": "user", "content": "把这句话翻译成英文：今天天气很好。"}], 64)
print("T0-1 翻译 | tokens=%s %s tok/s | %s" % (r["tokens"], r["tps"], r["content"]))
r = chat([{"role": "user", "content": "从1数到5，只输出数字，用空格分隔。"}], 48)
print("T0-2 计数 | tokens=%s %s tok/s | %s" % (r["tokens"], r["tps"], r["content"]))
r = chat([{"role": "user", "content": "小明有3个苹果，给了小红1个，又买了2个，现在有几个？只回答数字。"}], 48)
print("T0-3 推理 | tokens=%s %s tok/s | %s" % (r["tokens"], r["tps"], r["content"]))
print()

print("### T1 原生对照：完整角色卡 + 模型模板（无 App 指令）")
sys1 = "你是晓夜。\n\n" + DESC + "\n\n性格：" + PERS + "\n\n场景：" + SCEN
run_turns("T1", sys1, None, plain=True)

print("### T2 App「精简」管线复刻：压缩卡 + turnInstruction")
sys2, st2tok, st2stage = compress()
print("[T2] 压缩卡 stage=%d tokens=%d" % (st2stage, st2tok))
print("[T2] system=%s" % sys2)
print()
run_turns("T2", sys2, turn_content)

print("### DONE")
