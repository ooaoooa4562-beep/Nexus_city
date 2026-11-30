import asyncio, json, math, os, secrets
from aiohttp import web
rooms = {}
versions = {}
async def socket(request):
    ws = web.WebSocketResponse(max_msg_size=2048, heartbeat=20)
    await ws.prepare(request)
    room = None
    uid = secrets.token_hex(8)
    try:
        async for msg in ws:
            if msg.type != web.WSMsgType.TEXT: continue
            try:
                d = json.loads(msg.data)
                if not isinstance(d, dict): continue
                if room is None:
                    code = str(d.get("room", "")).upper()
                    if len(code)!=12 or any(c not in "0123456789ABCDEF" for c in code): continue
                    version = str(d.get("version",""))[:128]
                    if code in versions and versions[code]!=version:
                        await ws.send_json({"type":"mismatch"}); await ws.close(code=1008); break
                    versions[code]=version
                    peers = rooms.setdefault(code, {})
                    if len(peers)>=8:
                        await ws.close(code=1008); break
                    room = code
                    peers[uid] = ws
                    await ws.send_json({"type":"welcome","id":uid,"host":next(iter(peers))})
                    continue
                p = d.get("p")
                yaw = float(d.get("yaw",0))
                if not isinstance(p,list) or len(p)!=3: continue
                p = [float(v) for v in p]
                if not all(math.isfinite(v) and abs(v)<10000 for v in p+[yaw]): continue
                packet = {"type":"state","id":uid,"p":p,"yaw":yaw,"room":str(d.get("interior",""))[:80]}
                packet["car"] = max(-1,min(8,int(d.get("car",-1))))
                if uid==next(iter(rooms[room])):
                    packet["hour"]=float(d.get("hour",8))%24
                    packet["weather"]=max(0,min(2,int(d.get("weather",0))))
                for k, peer in list(rooms[room].items()):
                    if k!=uid and not peer.closed: await peer.send_json(packet)
            except (ValueError, TypeError, OverflowError, ConnectionError): continue
    finally:
        if room is not None:
            peers=rooms.get(room,{})
            peers.pop(uid,None)
            for peer in list(peers.values()):
                if not peer.closed:
                    try: await peer.send_json({"type":"leave","id":uid})
                    except ConnectionError: pass
            if not peers:
                rooms.pop(room,None)
                versions.pop(room,None)
    return ws
app=web.Application()
app.router.add_get("/ws",socket)
app.router.add_get("/",lambda r:web.Response(text="Nexus City relay"))
web.run_app(app,host="0.0.0.0",port=int(os.environ.get("PORT","10000")))
