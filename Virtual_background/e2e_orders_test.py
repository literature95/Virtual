"""委托订单（交易底座）端到端测试：真实后端 + 真实 PostgreSQL。

覆盖：
  发委托校验并冻结买家余额 → 接单 → 交付 → 确认完成（冻结款划给创作者）；
  取消 / 删除待接单订单时的退款；改预算的补冻结与退回；
  权限（买家 / 创作者 / 旁人）、状态机、并发接单、分页与入参校验。

会注册 3 个临时用户并产生若干测试订单，请在**测试库**上运行。
注册依赖后端「SMTP 未配置时下发 devCode」的降级逻辑。

用法（先启动后端并连上可写的 PostgreSQL）：
    python e2e_orders_test.py                       # 默认 http://localhost:8080
    set E2E_BASE=http://127.0.0.1:8080 && python e2e_orders_test.py
"""
import json
import os
import re
import sys
import threading
import time
import urllib.error
import urllib.request

BASE = os.environ.get("E2E_BASE", "http://localhost:8080")
results = []
ORDER_ID_RE = re.compile(r"^VD\d{8}-\d{6}$")


def req(method, path, token=None, body=None):
    url = BASE + path
    data = json.dumps(body).encode() if body is not None else None
    headers = {"Content-Type": "application/json"}
    if token:
        headers["Authorization"] = "Bearer " + token
    r = urllib.request.Request(url, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(r, timeout=15) as resp:
            raw = resp.read().decode()
            return resp.status, (json.loads(raw) if raw else None)
    except urllib.error.HTTPError as e:
        raw = e.read().decode()
        try:
            return e.code, (json.loads(raw) if raw else None)
        except Exception:
            return e.code, raw


def check(name, cond, detail=""):
    status = "PASS" if cond else "FAIL"
    results.append((status, name, detail))
    print(f"[{status}] {name} {detail}")


def wallet(token):
    s, r = req("GET", "/api/auth/me", token)
    u = (r or {}).get("user") or {}
    return u.get("coinBalance"), u.get("coinFrozen")


def is_wallet(token, balance, frozen):
    b, f = wallet(token)
    return b == balance and f == frozen


def register(name):
    email = f"e2e_order_{name}_{ts}@example.com"
    s, c = req("POST", "/api/auth/send-code",
               body={"email": email, "purpose": "register"})
    code = (c or {}).get("devCode")
    if not code:
        print("无法注册测试用户：后端未下发 devCode（SMTP 已配置？请在测试环境运行）")
        sys.exit(2)
    s, r = req("POST", "/api/auth/register",
               body={"email": email, "code": code,
                     "password": "Passw0rd!e2e", "nickname": name})
    user = (r or {}).get("user") or {}
    return (r or {}).get("token"), user.get("id"), user


ts = int(time.time())
print(f"BASE = {BASE}")

# ── 准备：买家 A、创作者 B、旁人 C ─────────────────────────────
tokA, idA, userA = register("buyer_a")
tokB, idB, _ = register("creator_b")
tokC, idC, _ = register("creator_c")
check("注册返回 token + id", bool(tokA and idA and tokB and idB and tokC and idC))
check("新用户默认赠送 1000 金币、冻结 0",
      userA.get("coinBalance") == 1000 and userA.get("coinFrozen") == 0,
      f"balance={userA.get('coinBalance')} frozen={userA.get('coinFrozen')}")

# ── 发委托：鉴权与入参 ─────────────────────────────────────────
s, r = req("POST", "/api/orders", body={"title": "x", "budget": 10})
check("未登录发委托 → 401", s == 401, f"status={s}")
s, r = req("POST", "/api/orders", tokA, {"budget": 10})
check("缺标题 → 400", s == 400, f"status={s}")
for bad in [0, -5, "abc", 300.5, None]:
    s, r = req("POST", "/api/orders", tokA, {"title": "t", "budget": bad})
    check(f"非法预算 {bad!r} → 400", s == 400, f"status={s}")

# ── 发委托：余额不足 ───────────────────────────────────────────
s, r = req("POST", "/api/orders", tokA,
           {"title": "太贵的委托", "budget": 2000})
check("余额不足 → 402 + INSUFFICIENT_BALANCE", s == 402 and (r or {}).get("code") == "INSUFFICIENT_BALANCE",
      f"status={s} body={r}")
check("余额不足时不产生任何扣款", is_wallet(tokA, 1000, 0), f"wallet={wallet(tokA)}")

# ── 发委托：成功，余额划入冻结 ─────────────────────────────────
s, r = req("POST", "/api/orders", tokA,
           {"title": "写一首关于深夜便利店的歌", "description": "两分钟，温暖一点",
            "budget": 300, "targetModel": "suno-v5"})
o1 = (r or {}).get("order") or {}
check("发委托成功 → 201", s == 201, f"status={s} body={r}")
check("订单号格式 VDyyyymmdd-6 位序号", bool(ORDER_ID_RE.match(o1.get("id", ""))), o1.get("id"))
check("初始状态 pending、creator 为空", o1.get("status") == "pending" and o1.get("creator") is None)
check("买家 / 预算 / 目标模型回显正确",
      (o1.get("buyer") or {}).get("id") == idA and o1.get("budget") == 300 and o1.get("targetModel") == "suno-v5")
check("缺省内容分级为 SFW（isR18=false）", o1.get("isR18") is False, f"isR18={o1.get('isR18')}")
check("响应带调用者最新余额：可用 700 / 冻结 300",
      r.get("myCoinBalance") == 700 and r.get("myCoinFrozen") == 300)
check("/api/auth/me 反映扣除与冻结", is_wallet(tokA, 700, 300), f"wallet={wallet(tokA)}")

# ── 查询：列表 / 过滤 / 详情 / 入参 ────────────────────────────
oid1 = o1["id"]
s, r = req("GET", "/api/orders")
items = (r or {}).get("items") or []
check("列表包含新订单且带分页字段",
      s == 200 and any(i["id"] == oid1 for i in items) and "total" in (r or {}) and "hasMore" in (r or {}))
check("列表项形状与详情一致（同一映射入口）",
      items and items[0].keys() == {"id", "status", "title", "description", "budget", "targetModel",
                                    "isR18", "createdAt", "updatedAt", "buyer", "creator"})
s, r = req("GET", "/api/orders?mine=buyer", tokA)
check("?mine=buyer 买家能看到自己的订单", any(i["id"] == oid1 for i in (r or {}).get("items", [])))
s, r = req("GET", "/api/orders?mine=buyer", tokB)
check("?mine=buyer 看不到别人的订单", not any(i["id"] == oid1 for i in (r or {}).get("items", [])))
s, r = req("GET", "/api/orders?mine=creator", tokB)
check("接单前 ?mine=creator 查不到", not any(i["id"] == oid1 for i in (r or {}).get("items", [])))
s, r = req("GET", "/api/orders?status=completed")
check("?status=completed 不含待接单订单", not any(i["id"] == oid1 for i in (r or {}).get("items", [])))
s, r = req("GET", f"/api/orders?buyerId={idA}")
check("?buyerId 过滤生效", any(i["id"] == oid1 for i in (r or {}).get("items", [])))
s, r = req("GET", f"/api/orders?creatorId={idB}")
check("?creatorId 过滤生效（尚未接单）", not any(i["id"] == oid1 for i in (r or {}).get("items", [])))
s, r = req("GET", f"/api/orders/{oid1}")
check("详情接口返回订单", s == 200 and (r or {}).get("id") == oid1)
s, r = req("GET", "/api/orders/VD20990101-999999")
check("不存在的订单 → 404", s == 404, f"status={s}")
s, r = req("GET", "/api/orders?status=bogus")
check("非法 status → 400", s == 400, f"status={s}")
s, r = req("GET", "/api/orders?buyerId=not-a-uuid")
check("非法 UUID → 400", s == 400, f"status={s}")
s, r = req("GET", "/api/orders?mine=buyer")
check("未登录用 mine → 401", s == 401, f"status={s}")
s, r = req("GET", "/api/orders?limit=0")
check("limit=0 → 400", s == 400, f"status={s}")

# ── 权限与状态机（接单前）──────────────────────────────────────
s, r = req("PATCH", f"/api/orders/{oid1}", None, {"status": "processing"})
check("未登录流转 → 401", s == 401, f"status={s}")
s, r = req("PATCH", f"/api/orders/{oid1}", tokB, {"title": "改不动"})
check("旁人改需求 → 403", s == 403, f"status={s}")
s, r = req("DELETE", f"/api/orders/{oid1}", tokB)
check("旁人删除 → 403", s == 403, f"status={s}")
s, r = req("PATCH", f"/api/orders/{oid1}", tokA, {"status": "processing"})
check("买家接自己的单 → 403", s == 403, f"status={s}")
s, r = req("PATCH", f"/api/orders/{oid1}", tokA, {"status": "delivered"})
check("买家试图交付 → 403（只有接单的创作者可以交付）",
      s == 403, f"status={s} body={r}")
s, r = req("PATCH", f"/api/orders/{oid1}", tokA, {"status": "pending"})
check("目标 status=pending → 400", s == 400, f"status={s}")
s, r = req("PATCH", f"/api/orders/{oid1}", tokA, {"status": "bogus"})
check("目标 status 非法 → 400", s == 400, f"status={s}")
s, r = req("PATCH", f"/api/orders/{oid1}", tokB, {"status": "completed"})
check("旁人试图确认完成 → 403（只有买家可以确认）", s == 403, f"status={s}")
check("以上失败操作都没有动钱", is_wallet(tokA, 700, 300) and is_wallet(tokB, 1000, 0))

# ── 接单 ──────────────────────────────────────────────────────
s, r = req("PATCH", f"/api/orders/{oid1}", tokB, {"status": "processing"})
o = (r or {}).get("order") or {}
check("创作者接单 → 200，状态 processing，creator 回填",
      s == 200 and o.get("status") == "processing" and (o.get("creator") or {}).get("id") == idB,
      f"status={s} body={r}")
check("接单不动钱", is_wallet(tokA, 700, 300) and is_wallet(tokB, 1000, 0))
s, r = req("GET", "/api/orders?mine=creator", tokB)
check("接单后 ?mine=creator 能查到", any(i["id"] == oid1 for i in (r or {}).get("items", [])))

# ── 进行中 ────────────────────────────────────────────────────
s, r = req("PATCH", f"/api/orders/{oid1}", tokA, {"status": "cancelled"})
check("已接单后买家取消 → 409", s == 409, f"status={s}")
s, r = req("PATCH", f"/api/orders/{oid1}", tokA, {"title": "改不动了"})
check("已接单后改需求 → 409", s == 409, f"status={s}")
s, r = req("PATCH", f"/api/orders/{oid1}", tokC, {"status": "delivered"})
check("非接单创作者交付 → 403", s == 403, f"status={s}")
s, r = req("PATCH", f"/api/orders/{oid1}", tokB, {"status": "completed"})
check("创作者在交付前确认完成 → 403（只有买家可以确认）", s == 403, f"status={s}")

# ── 交付 → 确认完成：冻结款划给创作者 ─────────────────────────
s, r = req("PATCH", f"/api/orders/{oid1}", tokB, {"status": "delivered"})
check("创作者交付 → delivered", s == 200 and (r or {}).get("order", {}).get("status") == "delivered")
s, r = req("PATCH", f"/api/orders/{oid1}", tokB, {"status": "completed"})
check("创作者替买家确认 → 403", s == 403, f"status={s}")
check("确认完成前钱仍在冻结", is_wallet(tokA, 700, 300) and is_wallet(tokB, 1000, 0))
s, r = req("PATCH", f"/api/orders/{oid1}", tokA, {"status": "completed"})
check("买家确认完成 → completed",
      s == 200 and (r or {}).get("order", {}).get("status") == "completed", f"status={s} body={r}")
check("完成后买家：可用 700 不变、冻结清零", is_wallet(tokA, 700, 0), f"wallet={wallet(tokA)}")
check("完成后创作者入账 300", is_wallet(tokB, 1300, 0), f"wallet={wallet(tokB)}")
s, r = req("PATCH", f"/api/orders/{oid1}", tokC, {"status": "processing"})
check("终态不能再流转（旁人接单）→ 409 INVALID_TRANSITION",
      s == 409 and (r or {}).get("code") == "INVALID_TRANSITION", f"status={s} body={r}")
s, r = req("PATCH", f"/api/orders/{oid1}", tokB, {"status": "delivered"})
check("终态不能再流转（创作者再交付）→ 409 INVALID_TRANSITION",
      s == 409 and (r or {}).get("code") == "INVALID_TRANSITION", f"status={s} body={r}")
s, r = req("DELETE", f"/api/orders/{oid1}", tokA)
check("已完成的订单不能删 → 409", s == 409, f"status={s}")

# ── 改预算：补冻结 / 退回差额 ─────────────────────────────────
s, r = req("POST", "/api/orders", tokA, {"title": "改预算测试", "budget": 100})
o2 = (r or {}).get("order") or {}
oid2 = o2.get("id")
check("再发一笔 100 → 600 / 100", s == 201 and is_wallet(tokA, 600, 100), f"wallet={wallet(tokA)}")
s, r = req("PATCH", f"/api/orders/{oid2}", tokA, {"budget": 250})
check("预算 100 → 250：再冻结 150 → 450 / 250",
      s == 200 and (r or {}).get("order", {}).get("budget") == 250 and is_wallet(tokA, 450, 250),
      f"status={s} wallet={wallet(tokA)}")
s, r = req("PATCH", f"/api/orders/{oid2}", tokA, {"budget": 5000})
check("预算上调超过可用余额 → 402，账目不变",
      s == 402 and (r or {}).get("code") == "INSUFFICIENT_BALANCE" and is_wallet(tokA, 450, 250),
      f"status={s} wallet={wallet(tokA)}")
s, r = req("PATCH", f"/api/orders/{oid2}", tokA, {"budget": 80})
check("预算 250 → 80：退回 170 → 620 / 80",
      s == 200 and (r or {}).get("order", {}).get("budget") == 80 and is_wallet(tokA, 620, 80),
      f"wallet={wallet(tokA)}")
s, r = req("PATCH", f"/api/orders/{oid2}", tokA,
           {"title": "新标题", "description": "新描述", "targetModel": ""})
check("改标题 / 描述，空串清空目标模型",
      s == 200 and (r or {}).get("order", {}).get("title") == "新标题"
      and (r or {}).get("order", {}).get("description") == "新描述"
      and (r or {}).get("order", {}).get("targetModel") is None, f"status={s} body={r}")
s, r = req("PATCH", f"/api/orders/{oid2}", tokA, {"status": "cancelled", "title": "混在一起"})
check("status 与需求字段同时改 → 400", s == 400, f"status={s}")
s, r = req("PATCH", f"/api/orders/{oid2}", tokA, {})
check("空请求体 → 400", s == 400, f"status={s}")

# ── 取消：冻结款退回 ──────────────────────────────────────────
s, r = req("PATCH", f"/api/orders/{oid2}", tokA, {"status": "cancelled"})
check("买家取消 → cancelled，冻结款退回 → 700 / 0",
      s == 200 and (r or {}).get("order", {}).get("status") == "cancelled" and is_wallet(tokA, 700, 0),
      f"status={s} wallet={wallet(tokA)}")
s, r = req("PATCH", f"/api/orders/{oid2}", tokA, {"title": "取消了还想改"})
check("已取消后改需求 → 409", s == 409, f"status={s}")
s, r = req("PATCH", f"/api/orders/{oid2}", tokB, {"status": "processing"})
check("已取消的订单不能再接 → 409", s == 409, f"status={s}")

# ── 删除：待接单删除先退款，已取消直接删 ──────────────────────
s, r = req("POST", "/api/orders", tokA, {"title": "待接单即删", "budget": 50})
oid3 = (r or {}).get("order", {}).get("id")
check("再发一笔 50 → 650 / 50", s == 201 and is_wallet(tokA, 650, 50), f"wallet={wallet(tokA)}")
s, r = req("DELETE", f"/api/orders/{oid3}", tokA)
check("删除待接单订单 → 200，托管款退回 → 700 / 0",
      s == 200 and (r or {}).get("deleted") is True and is_wallet(tokA, 700, 0),
      f"status={s} wallet={wallet(tokA)}")
s, r = req("GET", f"/api/orders/{oid3}")
check("删除后查询 → 404", s == 404, f"status={s}")
s, r = req("DELETE", f"/api/orders/{oid2}", tokA)
check("删除已取消订单 → 200", s == 200, f"status={s}")
check("删除已取消订单不影响余额", is_wallet(tokA, 700, 0), f"wallet={wallet(tokA)}")

# ── 并发接单：只有一个赢家 ────────────────────────────────────
s, r = req("POST", "/api/orders", tokA, {"title": "抢单", "budget": 10})
oid4 = (r or {}).get("order", {}).get("id")
outcomes = {}


def accept(name, token):
    outcomes[name] = req("PATCH", f"/api/orders/{oid4}", token, {"status": "processing"})


threads = [threading.Thread(target=accept, args=(n, t)) for n, t in (("B", tokB), ("C", tokC))]
for t in threads:
    t.start()
for t in threads:
    t.join()
codes = sorted(v[0] for v in outcomes.values())
winner = next((n for n, v in outcomes.items() if v[0] == 200), None)
s, r = req("GET", f"/api/orders/{oid4}")
creator_id = ((r or {}).get("creator") or {}).get("id")
check("两人同时接单：恰好一个成功，另一个 409",
      codes == [200, 409], f"codes={codes} B={outcomes['B'][0]} C={outcomes['C'][0]}")
check("订单的创作者就是赢家", winner is not None and creator_id == (idB if winner == "B" else idC),
      f"winner={winner} creator={creator_id}")

# ── 分页（用 ?mine=buyer 断言，重跑时不受库里历史订单影响）──────
pagination_ids = []
for i in range(3):
    s, r = req("POST", "/api/orders", tokA, {"title": f"分页 {i}", "budget": 1})
    pagination_ids.append((r or {}).get("order", {}).get("id"))
s, r = req("GET", "/api/orders?mine=buyer&limit=2&offset=0", tokA)
total = (r or {}).get("total")
check("买家名下共 5 单（1 完成 + 1 进行中 + 3 新发），limit=2 返回 2 条且 hasMore=true",
      s == 200 and len((r or {}).get("items", [])) == 2
      and (r or {}).get("hasMore") is True and total == 5, f"total={total}")
s, r = req("GET", f"/api/orders?mine=buyer&limit=2&offset={total - 1}", tokA)
check("翻到最后一页：1 条、hasMore=false",
      len((r or {}).get("items", [])) == 1 and (r or {}).get("hasMore") is False,
      f"items={len((r or {}).get('items', []))} total={total}")
s, r = req("GET", "/api/orders?mine=buyer", tokA)
check("全量列表条数 = total", len((r or {}).get("items", [])) == total == 5)
s, r = req("GET", "/api/orders?limit=999")
check("limit 超上限被压到 100", (r or {}).get("limit") == 100, f"limit={(r or {}).get('limit')}")

# ── 内容分级 R18 / SFW ────────────────────────────────────────
s, r = req("POST", "/api/orders", tokA, {"title": "R18 委托", "budget": 1, "isR18": True})
oid_r18 = (r or {}).get("order", {}).get("id")
check("发布 R18 委托 → isR18=true", s == 201 and (r or {}).get("order", {}).get("isR18") is True,
      f"status={s}")
s, r = req("GET", "/api/orders?status=pending&r18=1")
ids = [i["id"] for i in (r or {}).get("items", [])]
check("?r18=1 只含 R18 订单", oid_r18 in ids and oid4 not in ids, f"ids={ids}")
s, r = req("GET", "/api/orders?status=pending&r18=0")
ids = [i["id"] for i in (r or {}).get("items", [])]
check("?r18=0 不含 R18 订单，但含其它待接单订单",
      oid_r18 not in ids and pagination_ids[0] in ids, f"ids={ids}")
s, r = req("GET", "/api/orders?r18=bogus")
check("非法 r18 参数 → 400", s == 400, f"status={s}")
s, r = req("PATCH", f"/api/orders/{oid_r18}", tokA, {"isR18": False})
check("待接单可改分级 R18 → SFW",
      s == 200 and (r or {}).get("order", {}).get("isR18") is False, f"status={s}")
s, r = req("PATCH", f"/api/orders/{oid_r18}", tokA, {"isR18": "yes"})
check("分级传非布尔 → 400", s == 400, f"status={s}")

# ── 收尾：买家可用 + 冻结 = 1000 − 已完成支出 − 仍冻结的订单 ────
# 已完成 300（o1）；仍在冻结的：抢单 10 + 分页 3 + R18 1 = 14
check("全程账目守恒：可用 686 + 冻结 14 = 700", is_wallet(tokA, 686, 14), f"wallet={wallet(tokA)}")

# ── 汇总 ──────────────────────────────────────────────────────
passed = sum(1 for s, _, _ in results if s == "PASS")
failed = [n for s, n, _ in results if s == "FAIL"]
print(f"\n{passed}/{len(results)} passed")
if failed:
    print("FAILED:")
    for n in failed:
        print("  -", n)
    sys.exit(1)
print("ALL PASS")
