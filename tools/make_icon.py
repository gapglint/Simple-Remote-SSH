# 점검연결 아이콘: 청록 둥근 사각형 + 흰 '>_' (원격 명령) + 초록 점 (연결됨). 실행: python tools/make_icon.py
from PIL import Image, ImageDraw
S = 256
img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
d = ImageDraw.Draw(img)
d.rounded_rectangle((8, 8, S - 8, S - 8), radius=48, fill=(17, 94, 107, 255))
w = 22
d.line([(62, 86), (118, 128), (62, 170)], fill="white", width=w, joint="curve")
d.line([(134, 172), (196, 172)], fill="white", width=w)
d.ellipse((176, 40, 216, 80), fill=(70, 214, 120, 255))
img.save("src/RemoteCheck/icon.ico", sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
img.save("docs/icon_preview.png")
