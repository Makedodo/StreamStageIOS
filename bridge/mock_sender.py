#!/usr/bin/env python3
"""Локальный WebSocket-сервер для тестирования интерактивных эвентов на iPhone.

Запуск:
    pip install websockets
    python bridge/mock_sender.py
"""
import asyncio
import json
import random

try:
    import websockets
except ImportError:
    raise SystemExit("Установите зависимость: pip install websockets")

SAMPLE_EVENTS = [
    {"type": "gift", "user": "alex", "giftName": "rose", "amount": 1},
    {"type": "gift", "user": "maria", "giftName": "finger heart", "amount": 1},
    {"type": "gift", "user": "dmitry", "giftName": "galaxy", "amount": 1},
    {"type": "like", "user": "kate", "amount": 5},
    {"type": "follow", "user": "ivan"},
    {"type": "comment", "user": "sergey", "comment": "!flash"},
]


async def handler(websocket):
    print("iPhone подключился!")
    try:
        while True:
            event = random.choice(SAMPLE_EVENTS)
            payload = json.dumps(event, ensure_ascii=False)
            await websocket.send(payload)
            print("Отправлено:", payload)
            await asyncio.sleep(3.5)
    except websockets.ConnectionClosed:
        print("Клиент отключился")


async def main():
    async with websockets.serve(handler, "0.0.0.0", 8765):
        print("WebSocket-мост запущен на ws://0.0.0.0:8765")
        await asyncio.Future()


if __name__ == "__main__":
    asyncio.run(main())
