"""Local-only speech gateway. Run with Python 3.11 and Ollama."""
import base64
import io
import json
import os
import wave
from http.server import BaseHTTPRequestHandler, HTTPServer
from urllib.request import Request, urlopen

from faster_whisper import WhisperModel

recognizer = WhisperModel(os.getenv("WHISPER_MODEL", "base"), device="cpu", compute_type="int8")
history = {}
roles = {
    "inn": "Ты содержишь таверну. Выдаёшь заказы и платишь за выполненные.",
    "shop": "Ты купчиха Тея. Покупаешь травы и эфирит. Кнопка B листает, A покупает.",
    "class": "Ты наставник Рун. Объясняй отличия воина, плута, чародея и следопыта.",
}


def talk(data):
    rate, channels = int(data["rate"]), int(data["channels"])
    if not 8000 <= rate <= 96000 or channels not in (1, 2):
        raise ValueError("format")
    raw = base64.b64decode(data["pcm"], validate=True)
    if not 0 < len(raw) <= 13 * rate * channels * 2:
        raise ValueError("duration")
    stream = io.BytesIO()
    with wave.open(stream, "wb") as w:
        w.setparams((channels, 2, rate, 0, "NONE", "NONE"))
        w.writeframes(raw)
    stream.seek(0)
    segments, _ = recognizer.transcribe(stream, language="ru", beam_size=1, vad_filter=True)
    words = " ".join(s.text for s in segments).strip()
    if not words:
        return {"text": "Повтори, странник. Ветер унёс твои слова."}
    npc = str(data["npc"])[:50]
    prompt = (roles[data["job"]] + f" Твоё имя {npc}. Путник — {data['role']}. "
              f"Журнал: {data['quest']}. Лунолист на юге, эфирит на севере, подземелье "
              "за таверной на севере. Отвечай по-русски в образе, до 180 знаков. "
              "Не выдумывай награды. JSON с полями text (ответ) и contract (true только "
              "при явной просьбе взять или сдать заказ в таверне).")
    user = {"role": "user", "content": words[:600]}
    memory = history.get(npc, [])
    payload = {"model": os.getenv("ASTRALIS_MODEL", "qwen2.5:3b"), "stream": False,
               "format": "json", "options": {"num_predict": 180},
               "messages": [{"role": "system", "content": prompt}, *memory, user]}
    req = Request("http://127.0.0.1:11434/api/chat", json.dumps(payload).encode(),
                  {"Content-Type": "application/json"})
    with urlopen(req, timeout=65) as response:
        message = json.load(response)["message"]
    answer = json.loads(message["content"])
    history[npc] = (memory + [user, message])[-6:]
    return {"text": str(answer["text"])[:220], "contract": answer.get("contract") is True}


class Handler(BaseHTTPRequestHandler):
    def do_POST(self):
        if self.path != "/talk" or self.headers.get("Origin") or self.headers.get_content_type() != "application/json":
            return self.send_error(403)
        try:
            size = int(self.headers["Content-Length"])
            if not 0 < size <= 7000000:
                return self.send_error(413)
            output = json.dumps(talk(json.loads(self.rfile.read(size)))).encode()
        except Exception as exc:
            print(type(exc).__name__)
            return self.send_error(502)
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(output)))
        self.end_headers()
        self.wfile.write(output)


if __name__ == "__main__":
    HTTPServer(("127.0.0.1", 8787), Handler).serve_forever()
