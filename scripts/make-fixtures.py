from pathlib import Path
from reportlab.pdfgen import canvas
from reportlab.lib.colors import HexColor
from PIL import Image, ImageDraw, ImageFont
import hashlib, json

root = Path(__file__).resolve().parents[1]
out = root / 'fixtures'
out.mkdir(exist_ok=True)
font_path = '/System/Library/Fonts/Helvetica.ttc'
im = Image.new('RGB', (1000, 660), '#163735')
d = ImageDraw.Draw(im)
d.rounded_rectangle((44, 44, 956, 616), radius=24, fill='#eff5ec')
d.text((90, 92), 'NoteNaru', font=ImageFont.truetype(font_path, 64), fill='#163735')
d.text((90, 210), 'PHOTO / NN-PHOTO-01', font=ImageFont.truetype(font_path, 36), fill='#163735')
d.text((90, 280), 'Wi-Fi insertion test', font=ImageFont.truetype(font_path, 30), fill='#3f605d')
for x, color in [(110, '#e7b459'), (330, '#478e88'), (550, '#6b76ae')]:
    d.ellipse((x, 380, x+150, 530), fill=color)
d.text((770, 510), '01', font=ImageFont.truetype(font_path, 48), fill='#163735')
im.save(out / 'notenaru-photo.png')
c = canvas.Canvas(str(out / 'notenaru-original.pdf'), pagesize=(595, 842), invariant=1)
c.setTitle('NoteNaru original PDF - sequence fixture')
for page in (1, 2):
    c.setFillColor(HexColor('#163735')); c.rect(0, 670, 595, 172, fill=1, stroke=0)
    c.setFillColor(HexColor('#ffffff')); c.setFont('Helvetica-Bold', 32)
    c.drawString(48, 755, 'NoteNaru / original PDF')
    c.setFont('Helvetica', 18); c.drawString(48, 711, f'NN-PDF-0{page}  |  Page {page} of 2')
    c.setFillColor(HexColor('#163735')); c.setFont('Helvetica-Bold', 100); c.drawString(48, 490, str(page))
    c.setFont('Helvetica', 17)
    c.drawString(48, 410, 'Original order must remain: 1, then 2.')
    c.drawString(48, 374, 'Existing note content must remain unchanged.')
    c.setLineWidth(1); c.line(48, 310, 547, 310)
    c.setFont('Helvetica', 10); c.drawString(48, 74, f'NoteNaru acceptance fixture / NN-PDF-0{page}')
    c.showPage()
c.save()
manifest = {p.name: {'sha256': hashlib.sha256(p.read_bytes()).hexdigest(), 'bytes': p.stat().st_size} for p in out.iterdir() if p.suffix in ('.png', '.pdf')}
(out / 'manifest.json').write_text(json.dumps(manifest, indent=2) + '\n')
print(json.dumps(manifest, indent=2))
