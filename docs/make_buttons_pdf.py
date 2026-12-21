import html, pathlib

C = 62; G = 7; PITCH = C + G; M = 22
SIZE = M * 2 + 9 * PITCH - G
TOP = ["▲", "▼", "◀", "▶", "Session", "Note", "Custom", "Capture|MIDI"]
RIGHT = ["Volume", "Pan", "Send A", "Send B", "Stop|Clip", "Mute", "Solo", "Record|Arm"]

def txt(x, y, s, size, fill, weight=700):
    lines = str(s).split("|")
    y0 = y - (len(lines) - 1) * size * 0.55
    return "".join(f'<text x="{x}" y="{y0 + i * size * 1.1}" font-size="{size}" fill="{fill}" font-weight="{weight}" '
                   f'text-anchor="middle" dominant-baseline="central">{html.escape(l)}</text>' for i, l in enumerate(lines))

def button(col, row, fill, label="", color="#fff", size=13, stroke="#4a4d55", sw=1.5, rx=7):
    x, y = M + col * PITCH, M + row * PITCH
    return (f'<rect x="{x}" y="{y}" width="{C}" height="{C}" rx="{rx}" fill="{fill}" stroke="{stroke}" stroke-width="{sw}"/>'
            + txt(x + C / 2, y + C / 2, label, size, color))

def device(top=None, right=None, pad=None, extra=""):
    """top: {index: (fill,label)}; right: {index: (fill,label)}; pad: f(col,row)->(fill,label,color)."""
    top, right = top or {}, right or {}
    s = [f'<svg viewBox="0 0 {SIZE} {SIZE}" xmlns="http://www.w3.org/2000/svg">',
         f'<rect width="{SIZE}" height="{SIZE}" rx="26" fill="#17181c"/>']
    for i, name in enumerate(TOP):
        fill, label = top.get(i, ("#2b2d33", name))
        s.append(button(i, 0, fill, label, size=22 if label in "▲▼◀▶" else 13))
    s.append(txt(M + 8 * PITCH + C / 2, M + C / 2, "✦", 30, "#9a9da6"))
    for i, name in enumerate(RIGHT):
        fill, label = right.get(i, ("#2b2d33", name))
        s.append(button(8, i + 1, fill, label))
    for row in range(8):
        for col in range(8):
            fill, label, color = pad(col, row) if pad else ("#3a3d45", "", "#fff")
            s.append(button(col, row + 1, fill, label, color, 14, rx=5))
    s.append(extra + "</svg>")
    return "".join(s)

def table(rows, head=("Кнопка", "Что делает")):
    h = "".join(f"<th>{c}</th>" for c in head)
    b = "".join("<tr>" + "".join(f"<td>{c}</td>" for c in r) + "</tr>" for r in rows)
    return f"<table><tr>{h}</tr>{b}</table>"

def chip(color, text=""):
    return f'<span class="chip" style="background:{color}"></span>{text}'

pages = []
def page(title, lead, picture, side):
    pages.append(f'<section><h1>{title}</h1><p class="lead">{lead}</p>'
                 f'<div class="cols"><div class="pic">{picture}</div><div class="side">{side}</div></div>'
                 f'<footer>Launchpad X для Akai MPC 3.11+ · стр. {len(pages) + 1} из 8</footer></section>')

# 1. Session
demo = {(0,0):"#1e88e5",(1,0):"#8e24aa",(2,0):"#00bfa5",(0,1):"#1e88e5",(1,1):"#2ecc40",(2,1):"#00bfa5",
        (0,2):"#1e88e5",(3,2):"#f4511e",(1,3):"#8e24aa",(4,0):"#e53935",(5,1):"#fdd835"}
page("Session — запуск клипов", "Основной экран. Квадрат 8×8 повторяет Clip Matrix MPC: столбец — трек, строка — сцена. Цвета клипов берутся из MPC.",
     device(top={4:("#2e7d32","Session")}, right={i:(["#1e88e5","#2ecc40","#00bfa5","#f4511e","#3a3d45","#3a3d45","#3a3d45","#3a3d45"][i],"▷") for i in range(8)},
            pad=lambda c,r:(demo.get((c,r),"#3a3d45"), "REC" if (c,r)==(4,0) else ("▶" if (c,r)==(1,1) else ""), "#fff")),
     table([["Пэд", "Запустить, остановить или записать клип"],
            ["Правый столбец ▷", "Запустить сцену (всю строку)"],
            ["▲ ▼", "Сдвинуть окно на 1 сцену"],
            ["◀ ▶", "Сдвинуть окно на 1 трек; открывшийся трек выбирается, микшер прокручивается за ним"],
            ["Session", "Включить или выключить Mixer (стр. 3)"],
            ["Note", "Ноты или драм-пэды (стр. 5)"],
            ["Custom", "Штатные Custom-режимы Launchpad"],
            ["Capture MIDI<br>коротко", "Аудио-трек — Record, остальные — Overdub. Ещё раз — стоп записи"],
            ["Capture MIDI<br>удерживать", "<b>SHIFT</b> (стр. 2)"]])
     + "<h2>Подсветка</h2>" + table([[chip("#1e88e5","цвет клипа"), "Клип в ячейке"],
            [chip("#2ecc40","зелёная пульсация"), "Клип играет"], ["мигание", "Ждёт запуска или остановки"],
            [chip("#e53935","красный"), "Идёт запись"],
            ["Кнопка сцены", "цвет сцены: тусклая — есть клипы, яркая — играет, мигает — ожидание, не горит — пусто"]], ("Цвет", "Значит")))

# 2. SHIFT
shift = ["Play|Stop", "Record", "Over|dub", "Metro|nome", "Stop all|clips", "Undo", "Redo", "Arm|1 / Multi"]
cols = ["#2e7d32","#c62828","#ef6c00","#f9a825","#0288d1","#00897b","#1565c0","#6a1b9a"]
page("SHIFT — удерживайте Capture MIDI", "Пока кнопка зажата, стрелки горят оранжевым, Capture — красным, а каждая кнопка транспорта — своим цветом. Активная функция горит ярче, запись и овердаб пульсируют.",
     device(top={0:("#e65100","▲"),1:("#e65100","▼"),2:("#e65100","◀"),3:("#e65100","▶"),4:("#6a1b9a","Q-Link"),
                 5:("#00695c","Drum /|Note"),7:("#d32f2f","SHIFT")},
            right={i:(cols[i], shift[i]) for i in range(8)},
            pad=lambda c,r:("#3a3d45","выбор" if (c,r)==(3,3) else "", "#fff")),
     table([["SHIFT + правый 1", "Play / Stop (с начала)"], ["SHIFT + правый 2", "Record"], ["SHIFT + правый 3", "Overdub"],
            ["SHIFT + правый 4", "Метроном вкл/выкл"], ["SHIFT + правый 5", "Остановить все клипы"],
            ["SHIFT + правый 6", "Undo"], ["SHIFT + правый 7", "Redo"],
            ["SHIFT + правый 8", "Rec Arm: <b>Single</b> (по умолчанию) или <b>Multi</b>"],
            ["SHIFT + ▲▼◀▶", "Сдвиг окна сразу на 8"], ["SHIFT + пэд", "Выбрать клип, не запуская"],
            ["SHIFT + Session", "Q-Link на фейдерах; повторно — следующие 8"],
            ["SHIFT + Note", "Авто → Драмы → Ноты → Авто"],
            ["SHIFT + кнопка трека", "Выбрать трек (в режиме Mixer)"],
            ["SHIFT на фейдерах", "Точная настройка Q-Link"]], ("Сочетание", "Что делает")))

# 3. Mixer
mc = ["#2e7d32","#ef6c00","#00838f","#283593","#c62828","#f9a825","#1565c0","#ad1457"]
mn = ["Volume","Pan","Send A","Send B","Stop|Clip","Mute","Solo","Record|Arm"]
page("Mixer — нажмите Session ещё раз", "Правый столбец становится функциями микшера. Для Stop, Mute, Solo и Arm нижний ряд пэдов превращается в кнопки восьми треков.",
     device(top={4:("#2e7d32","Session|Mixer")}, right={i:(mc[i], mn[i]) for i in range(8)},
            pad=lambda c,r:(("#f9a825", f"Трек|{c+1}", "#111") if r == 7 else ("#3a3d45","","#fff"))),
     table([["Volume", "8 фейдеров громкости"], ["Pan", "8 фейдеров панорамы"],
            ["Send A", "Send 1; повторное нажатие — Send 3"], ["Send B", "Send 2; повторное нажатие — Send 4"],
            ["Stop Clip", "Нижний ряд: остановить клипы трека"], ["Mute", "Нижний ряд: заглушить трек"],
            ["Solo", "Нижний ряд: соло"], ["Record Arm", "Нижний ряд: взвести трек на запись"]])
     + "<p>Повторное нажатие Stop / Mute / Solo / Arm убирает кнопки треков. Эти же четыре кнопки из режима фейдеров сразу возвращают к клипам.</p>"
     + "<h2>Нижний ряд</h2>" + table([["Stop", "ярко-красный — клип активен"], ["Mute", "яркий жёлтый — звучит, тусклый — заглушён"],
            ["Solo", "голубой — соло включено"], ["Arm", "ярко-красный — взведён"]], ("Режим", "Подсветка")))

# 4. Faders
def faders():
    out, hs = [], [5,7,4,6,3,8,5,2]
    cs = ["#1e88e5","#8e24aa","#00bfa5","#f4511e","#e53935","#fdd835","#43a047","#ec407a"]
    def pad(c,r):
        return (cs[c] if 7 - r < hs[c] else "#26282e", str(c+1) if r == 7 else "", "#fff")
    return device(top={4:("#2e7d32","Session")}, right={i:(mc[i], mn[i]) for i in range(8)}, pad=pad)
page("Фейдеры — громкость, панорама, посылы и Q-Link", "Каждый столбец — фейдер. Коснитесь нужной высоты или проведите пальцем по столбцу.",
     faders(),
     table([["Mixer → Volume / Pan", "Фейдеры 8 треков текущего окна"], ["Mixer → Send A / B", "Посылы 1–4"],
            ["SHIFT + Session", "Фейдеры Q-Link 1–8"], ["SHIFT + Session ещё раз", "Q-Link 9–16 и далее по кругу"],
            ["SHIFT + фейдер", "Точная настройка Q-Link"], ["◀ ▶", "Переход к соседним трекам"],
            ["Session", "Вернуться к клипам"]], ("Как", "Что получите"))
     + "<p>Цвет фейдера громкости, панорамы и посыла совпадает с цветом трека.</p>")

# 5. Note / Drum
banks = {"A":("#1565c0",0,4),"B":("#00838f",4,4),"C":("#6a1b9a",0,0),"D":("#ad1457",4,0)}
def drum(c,r):
    name = ("C" if c < 4 else "D") if r < 4 else ("A" if c < 4 else "B")
    color, c0, r0 = banks[name]
    n = (3 - (r - r0)) * 4 + (c - c0) + 1
    return (color, f"{name}{n:02d}", "#fff")
page("Note — ноты и драм-пэды", "На Drum-треке Launchpad сам переключается на 64 пэда: четыре банка MPC одновременно, с цветами пэдов из MPC.",
     device(top={5:("#00695c","Note")}, pad=drum),
     table([[chip("#1565c0","Банк A"), "левый нижний квадрант"], [chip("#00838f","Банк B"), "правый нижний"],
            [chip("#6a1b9a","Банк C"), "левый верхний"], [chip("#ad1457","Банк D"), "правый верхний"]], ("Банк","Где"))
     + "<p>Цвета на схеме условные, чтобы различить банки. На приборе пэды горят цветами из MPC.</p>"
     + "<h2>Другие треки</h2><p>Кнопка <b>Note</b> включает штатную клавиатуру Launchpad: лады и октавы (▲ ▼). Ноты идут в текущий трек MPC.</p>"
     + "<h2>Переключить вручную</h2><p><b>SHIFT + Note</b>: Авто (по типу трека) → Драмы → Ноты → Авто.</p>"
     + "<h2>Если нот не слышно</h2><p>MPC → Preferences → MIDI: для входа <i>Launchpad X LPX MIDI In</i> включите Track. У трека MIDI-вход — All или Launchpad X.</p>")

# 6. Cheat sheet + custom
left = table([["Capture коротко","Record / Overdub / стоп записи"],["SHIFT + 1…3","Play · Record · Overdub"],
    ["SHIFT + 4…5","Метроном · Stop all clips"],["SHIFT + 6…7","Undo · Redo"],["SHIFT + 8","Rec Arm Single / Multi"],
    ["SHIFT + стрелки","Сдвиг на 8"],["SHIFT + пэд","Выбрать клип"],["SHIFT + кнопка трека","Выбрать трек"],
    ["SHIFT + Session","Q-Link"],["SHIFT + Note","Авто / Драмы / Ноты"],["Session ×2","Mixer"],
    ["Send A / B повторно","Send 1↔3 / 2↔4"]], ("Шпаргалка","Действие"))
right = ("<h2>Свой Custom-режим (Novation Components)</h2><p>Необязательно. Чтобы Custom-пэды играли пэды MPC, назначьте им:</p>"
    + table([["10","36–51","Пэды 1–16 текущего банка (работает с Pad Grid)"],["9","36–51","Банк A"],["9","52–67","Банк C"],
             ["9","68–83","Банк B"],["9","84–99","Банк D"]], ("Канал","Ноты","Куда"))
    + "<h2>Перед началом</h2><p>На MPC: Preferences → Enhancements → <b>Unverified Controller Scripts</b>. Прошивка 3.11 или новее.</p>"
    + "<h2>Проверено</h2><p>MPC Live III, прошивка 3.11.0.14 (бета). Схемы нарисованы упрощённо и не являются фотографиями прибора.</p>")
page("Шпаргалка", "Всё главное на одной странице.", "", "")
pages[-1] = pages[-1].replace('<div class="pic"></div><div class="side"></div>', f'<div class="half">{left}</div><div class="half">{right}</div>')


# 7. Performance (v2)
names = ["До","Ре","Ми","Фа","Соль","Ля","Си"]
def scale(c, r):
    deg = c + 3 * (7 - r)
    n = names[deg % 7]
    return ("#c2185b" if deg % 7 == 0 else "#37474f", n, "#fff")
page("Performance — световые волны (версия 2)", "SHIFT (Capture MIDI) + Custom включает режим, логотип становится розовым. Тот же жест выключает. После перезапуска скриптов режим выключен. Session в этом режиме — стр. 8.",
     device(top={0:("#e65100","▲"),1:("#e65100","▼"),2:("#e65100","◀"),3:("#e65100","▶"),6:("#c2185b","Custom"),7:("#d32f2f","SHIFT")}, pad=scale),
     "<h2>Драм-треки</h2><p>Каждый удар запускает цветную волну от нажатого пэда. Цвета — цвета пэдов MPC. Нужна прошивка 3.11 или новее.</p>"
     + "<h2>Мелодические треки (Plugin, Keygroup)</h2><p>Ноты играет Pad Grid MPC: гамма и тональность задаются на самом MPC. Скрипт раскладывает пэды сеткой 8×8 (на схеме до мажор):</p>"
     + table([["Нижний ряд", "до ре ми фа соль ля си до"], ["Каждый следующий ряд", "на кварту выше (старт с 4)"],
              ["▲ ▼", "октава вверх / вниз"], ["◀ ▶", "шаг ряда: 3 = кварта (по умолчанию), 4 = квинта и т. д."],
              ["Корневая нота", "подсвечена цветом MPC (на схеме розовая)"],
              ["Волны", "радужные, цвета случайные; от каждого нажатия расходятся кольца"],
              ["Пэд зажат", "продолжает пускать новые волны; отпустили — затихают"]], ("Что", "Как"))
     + "<p>Подтверждение смены октавы или шага приходит всплывающей надписью на MPC. Октава и шаг сбрасываются при перезапуске скриптов.</p>")

# 8. Performance Session
sc = ["#1e88e5","#8e24aa","#00bfa5","#f4511e","#fdd835","#43a047","#ec407a"]
clips = {(0,0):"#1e88e5",(1,0):"#8e24aa",(2,0):"#00bfa5",(0,1):"#1e88e5",(1,1):"#e040fb",(2,1):"#e040fb",(0,2):"#1e88e5",(3,2):"#f4511e",(4,3):"#fdd835",(1,4):"#8e24aa"}
def perf(c, r):
    if r == 7:
        return ("#2e7d32" if c < 3 else "#1b4d20", f"Стоп|{c+1}", "#fff")
    return (clips.get((c,r), "#3a3d45"), "▶" if (c,r) in ((1,1),(2,1)) else "", "#fff")
page("Performance Session — шоу-режим клипов", "Включите Performance (SHIFT + Custom) и нажмите Session. Обычный Session и Mixer при выключенном Performance работают как раньше.",
     device(top={4:("#c2185b","Session")}, right={i:((sc[i], "▷") if i < 7 else ("#2e7d32", "Stop|▸")) for i in range(8)}, pad=perf),
     table([["Пэд", "Запустить клип: от пэда расходится радужное кольцо"],
            ["Правые 1–7", "Запустить сцену: радужная волна от кнопки. Кнопка горит цветом сцены"],
            ["Нижний ряд пэдов", "Кнопки восьми треков; нажатие пускает волну вверх по столбцу"],
            ["Правая нижняя", "Переключает нижний ряд: <b>Stop → Mute → Solo → Arm</b>"],
            ["▲ ▼ ◀ ▶", "Как в обычном Session (с SHIFT — на 8)"],
            ["SHIFT + Session", "Q-Link на фейдерах"]])
     + "<h2>Цвет нижнего ряда и волны</h2>" + table([[chip("#2e7d32","Stop"), "зелёный; яркий — на треке активен клип"],
            [chip("#f9a825","Mute"), "жёлтый; тусклый — трек заглушён"], [chip("#1565c0","Solo"), "синий; яркий — соло включено"],
            [chip("#c62828","Arm"), "красный; яркий — трек взведён"]], ("Функция", "Подсветка"))
     + "<p><b>Играющие клипы</b> все вместе быстро перебирают цвета радуги. Ожидающие мигают зелёным, запись — красным.</p>"
     + "<p>В этом режиме 8-я сцена и 8-я строка клипов не видны: их место заняли переключатель и кнопки треков. Повторное нажатие Session не открывает Mixer.</p>")

css = """@page{size:A4 landscape;margin:0}*{margin:0;padding:0;box-sizing:border-box}
body{font-family:-apple-system,Helvetica,Arial,sans-serif;color:#17181c;-webkit-print-color-adjust:exact;print-color-adjust:exact}
section{width:297mm;height:209.5mm;padding:10mm 11mm;position:relative;overflow:hidden;break-after:page}section:last-child{break-after:auto}
h1{font-size:21pt}h2{font-size:11.5pt;margin:3.5mm 0 1.5mm}.lead{font-size:10.5pt;color:#555;margin:1.5mm 0 4mm}
.cols{display:flex;gap:8mm;align-items:flex-start}.pic{width:160mm;flex:none}.pic svg{width:100%;height:auto;display:block}
.side{flex:1}.half{flex:1}p{font-size:9.5pt;line-height:1.35;margin:2mm 0}
table{width:100%;border-collapse:collapse;font-size:9.3pt;line-height:1.25}th{text-align:left;border-bottom:1.5px solid #17181c;padding:1mm 1.5mm}
td{border-bottom:1px solid #ddd;padding:1.15mm 1.5mm;vertical-align:top}td:first-child{font-weight:600;white-space:nowrap}
.half table{font-size:10.5pt}.half td{padding:1.8mm 1.5mm}.half td:last-child{white-space:normal}
.chip{display:inline-block;width:3mm;height:3mm;border-radius:1mm;margin-right:1.5mm}
footer{position:absolute;bottom:4mm;right:11mm;font-size:8pt;color:#999}"""
pathlib.Path("guide.html").write_text(f'<!doctype html><html lang="ru"><meta charset="utf-8"><title>Launchpad X для MPC: кнопки</title><style>{css}</style><body>{"".join(pages)}</body></html>', "utf-8")
