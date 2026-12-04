#[
  test_ssd1306.nim - Complete test / demo of the ssd1306 library (runs in a loop)
  -------------------------------------------------------------------------------
  Description : Tries every function: pixel/getPixel, line, hline, vline, rect,
                circle, text (fonts, sizes, new lines, strange characters, erasing
                with color 0), images, rotations, invert, contrast, power off/on,
                text utilities, your own fonts and images. Messages on stdio (USB/UART).
  Target      : Raspberry Pi Pico / Pico 2 (RP2040, RP2350)
  Depends     : picostdlib >= 0.4.0, ssd1306.nim, utilssd1306.nim
  Wiring      : I2C1, SDA = GP14, SCL = GP15, address 0x3C (change the constants below)
  Version     : 1.0.0
  Tested      : RP2040 + SSD1306 128x64 (I2C), Nim 2.2.x, picostdlib 0.4.x
  Author      : Martin Andrea (Martinix75)
  Repository  : https://github.com/Martinix75/Raspberry_Pico/tree/main/Libs/ssd1306

  The MIT License (MIT)
  Copyright (c) 2022-2026 Martin Andrea (Martinix75)

  Permission is hereby granted, free of charge, to any person obtaining a copy
  of this software and associated documentation files (the "Software"), to deal
  in the Software without restriction, including without limitation the rights
  to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
  copies of the Software, and to permit persons to whom the Software is
  furnished to do so, subject to the following conditions:

  The above copyright notice and this permission notice shall be included in
  all copies or substantial portions of the Software.

  THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
  IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
  FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
  AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
  LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
  OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
  SOFTWARE.
]#

import std/random
import picostdlib
import picostdlib/hardware/[i2c, gpio, timer]
import picostdlib/pico/[time, stdio]
import ssd1306
import utilssd1306

const
  pinSda = 14
  pinScl = 15
  dispAddr = 0x3C'u8
  dispW = 128
  dispH = 64
  pause = 1500'u32  # ms between two tests

stdioInitAll()
sleepMs(1500)
echo "SSD1306 test - frameBuffer ", frameBufferVer, " - ssd1306 ", ssd1306Ver

discard i2c1.init(400_000)
for pin in [Gpio(pinSda), Gpio(pinScl)]:
  pin.setFunction(I2c)
  pin.pullUp()

let d = newSsd1306I2C(i2c=i2c1, lcdAdd=dispAddr, width=dispW, height=dispH)
var rnd = initRand(1975)

# your own drawings and font, defined here: the library is not touched
const heart = makeImg([0x0C'u, 0x1E, 0x3E, 0x7C, 0x3E, 0x1E, 0x0C], rows = 7)                 # 7 x 7
const smile = makeImg([0x3C'u, 0x42, 0x95, 0xA1, 0xA1, 0x95, 0x42, 0x3C], rows = 8)           # 8 x 8
var myFont = initChar("std").byteChar               # start from the std font...
myFont.setChar('o', [0x38, 0x44, 0x54, 0x44, 0x38])  # ...an "o" with a dot inside
myFont.setChar('*', [0x08, 0x2A, 0x1C, 0x2A, 0x08])  # ...and a different asterisk

# ---------------- helpers ----------------
proc centerX(s: string; size=1): int =
  ## x that centers a string (every character takes 6 pixels: 5 + 1 of space)
  (d.width - len(s)*6*size) div 2

proc title(s: string) =
  d.clear()
  d.rect(0, 0, d.width, d.height, 1)
  d.text(s, centerX(s), d.height div 2 - 4, 1)
  d.show()
  echo "--- ", s
  sleepMs(900)

proc showTimed(): int =
  ## show() with time measurement (us): the I2C transfer is the bottleneck
  let t0 = timeUs64()
  d.show()
  result = int(timeUs64() - t0)

# ---------------- tests ----------------
proc testPixel() =
  title("PIXEL")
  d.clear()
  var lit = 0
  for i in 1..600:
    let x = rnd.rand(0 ..< d.width)
    let y = rnd.rand(0 ..< d.height)
    if d.getPixel(x, y) == 0: lit += 1  # count only the new ones
    d.pixel(x, y, 1)
    if i mod 50 == 0: d.show()
  var counted = 0
  for x in 0 ..< d.width:
    for y in 0 ..< d.height:
      counted += d.getPixel(x, y)
  echo "pixels lit: ", lit, "  read back: ", counted, (if lit == counted: "  OK" else: "  ERROR!")
  echo "getPixel outside (expected -1): ", d.getPixel(-1, 0), " ", d.getPixel(d.width, 0)
  d.pixel(-5, -5, 1)                  # outside: ignored, no crash
  d.pixel(d.width+3, d.height+3, 1)
  d.show()
  sleepMs(pause)

proc testLines() =
  title("LINES")
  # fan from the top-left corner (every slope, steep ones included)
  d.clear()
  for x in countup(0, d.width-1, 8):
    d.line(0, 0, x, d.height-1, 1)
  for y in countup(0, d.height-1, 8):
    d.line(0, 0, d.width-1, y, 1)
  d.show()
  sleepMs(pause)
  # star from the center
  d.clear()
  let cx = d.width div 2
  let cy = d.height div 2
  for x in countup(0, d.width-1, 10):
    d.line(cx, cy, x, 0, 1)
    d.line(cx, cy, x, d.height-1, 1)
  for y in countup(0, d.height-1, 10):
    d.line(cx, cy, 0, y, 1)
    d.line(cx, cy, d.width-1, y, 1)
  d.show()
  sleepMs(pause)
  # grid with hline / vline
  d.clear()
  for x in countup(0, d.width-1, 8): d.vline(x, 0, d.height, 1)
  for y in countup(0, d.height-1, 8): d.hline(0, y, d.width, 1)
  d.show()
  sleepMs(pause)
  # lines going out of the display (clipped)
  d.clear()
  d.line(-50, -20, d.width+50, d.height+20, 1)
  d.line(-30, d.height+40, d.width+30, -40, 1)
  d.line(10, -100, 20, 200, 1)
  d.text("off screen", centerX("off screen"), 2, 1)
  d.show()
  sleepMs(pause)

proc testRects() =
  title("RECTANGLES")
  # concentric frames: the first one must touch all 4 edges
  d.clear()
  for i in countup(0, min(d.width, d.height) div 2 - 1, 4):
    d.rect(i, i, d.width-2*i, d.height-2*i, 1)
  d.show()
  sleepMs(pause)
  # filled + hole (color 0 inside a filled one) + outlines going out of the display
  d.clear()
  d.rect(4, 4, 50, 30, 1, fill=true)
  d.rect(14, 12, 30, 14, 0, fill=true)
  d.rect(70, -10, 40, 30, 1)
  d.rect(d.width-20, 40, 40, 40, 1)
  d.rect(-15, 40, 40, 15, 1, fill=true)
  d.show()
  sleepMs(pause)
  # animation: growing square, alternating color 1 / 0
  for k in 0..2:
    for s in countup(2, d.height, 4):
      d.rect((d.width-s) div 2, (d.height-s) div 2, s, s, (s div 4 + k) mod 2, fill=true)
      d.show()

proc testCircles() =
  title("CIRCLES")
  d.clear()
  let cx = d.width div 2
  let cy = d.height div 2
  for r in countup(2, d.height div 2 - 1, 4):
    d.circle(cx, cy, r, 1)
  d.show()
  sleepMs(pause)
  d.clear()
  d.circle(20, 20, 16, 1, fill=true)
  d.circle(20, 20, 8, 0, fill=true)                   # ring
  d.circle(64, 40, 12, 1)
  d.circle(64, 40, 0, 1)                              # radius 0 = one point
  d.circle(d.width-5, 5, 20, 1)                       # half outside (corner)
  d.circle(d.width-20, d.height+5, 18, 1, fill=true)  # half outside (bottom)
  d.show()
  sleepMs(pause)
  # bouncing ball, measuring show()
  var
    x = 20
    y = 15
    vx = 3
    vy = 2
    tShow = 0
  const r = 6
  for i in 1..120:
    d.clear()
    d.rect(0, 0, d.width, d.height, 1)
    d.circle(x, y, r, 1, fill=true)
    tShow += showTimed()
    x += vx
    y += vy
    if x-r <= 1 or x+r >= d.width-2: vx = -vx
    if y-r <= 1 or y+r >= d.height-2: vy = -vy
  echo "average show(): ", tShow div 120, " us"

proc testText() =
  title("TEXT")
  # the whole character table (32..127), 21 per row
  d.clear()
  var row = ""
  var y = 0
  for c in 32..127:
    row.add char(c)
    if row.len == 21 or c == 127:
      d.text(row, 1, y, 1)
      row = ""
      y += 9
  d.show()
  sleepMs(pause*2)
  # "test" font, sizes, new line
  d.clear()
  d.text("Font std", 0, 0, 1)
  d.text("Font test ABCDEG", 0, 10, 1, charType="test")
  d.text("Size 2", 0, 20, 1, size=2)
  d.text("Sz3", 70, 20, 1, size=3)
  d.text("line 1\nline 2", 0, 44, 1)
  d.show()
  sleepMs(pause*2)
  # strange characters: UTF-8, tab, control codes -> boxes, no crash
  d.clear()
  d.text("Strange:", 0, 0, 1)
  d.text("città è perché", 0, 12, 1)
  d.text("tab:\there", 0, 24, 1)
  d.text("°±§ " & $char(1) & $char(200), 0, 36, 1)
  d.text("a long text that goes out of the display", 0, 52, 1)
  d.show()
  sleepMs(pause*2)
  # inverted text (filled background, text with color 0)
  d.clear()
  d.rect(0, 0, d.width, 22, 1, fill=true)
  d.text("INVERSE", centerX("INVERSE", 2), 3, 0, size=2)
  d.text("normal", centerX("normal"), 34, 1)
  d.show()
  sleepMs(pause)
  # scrolling text (also with negative x) on a y that is not a multiple of 8
  let msg = "Nim on Raspberry Pico - SSD1306"
  for x in countdown(d.width, -len(msg)*6, 3):
    d.rect(0, 27, d.width, 10, 0, fill=true)  # erase only the stripe
    d.text(msg, x, 29, 1)
    d.show()

proc testImages() =
  title("IMAGES")
  d.clear()
  d.image(4, 4, 1, nameImg="img1")
  d.image(30, 4, 1, nameImg="iom1")
  d.image(4, 30, 1, nameImg="iom1")
  d.image(d.width-15, 40, 1, nameImg="iom1")  # clipped on the right
  d.image(70, -8, 1, nameImg="img1")          # clipped on the top
  d.show()
  sleepMs(pause)
  for x in countup(-40, d.width, 2):           # image crossing the display
    d.clear()
    d.image(x, (d.height-16) div 2, 1, nameImg="iom1")
    d.show()

proc testRotations() =
  title("ROTATIONS")
  for rot in 0..3:
    d.fbRotation = uint8(rot)
    d.clear()
    d.rect(0, 0, d.width, d.height, 1)
    d.text("ROT " & $rot, 3, 3, 1)
    d.text($d.width & "x" & $d.height, 3, 13, 1)
    let ax = d.width div 2                     # arrow: always points to the logical "up"
    d.line(ax, 26, ax, d.height-6, 1)
    d.line(ax, 26, ax-6, 34, 1)
    d.line(ax, 26, ax+6, 34, 1)
    d.circle(d.width-12, d.height-12, 7, 1, fill=true)  # dot in the bottom-right corner
    d.show()
    echo "rotation ", rot, ": ", d.width, " x ", d.height
    sleepMs(pause)
  d.fbRotation = 0

proc testCommands() =
  title("COMMANDS")
  d.clear()
  d.text("INVERT", centerX("INVERT", 2), 24, 1, size=2)
  d.show()
  for i in 1..4:
    d.invert(uint8(i mod 2))
    sleepMs(500)
  d.invert(0)
  d.clear()
  d.text("CONTRAST", centerX("CONTRAST", 2), 24, 1, size=2)
  d.rect(0, 0, d.width, d.height, 1)
  d.show()
  for c in countdown(255, 0, 15):
    d.contrast(uint8(c))
    sleepMs(60)
  for c in countup(0, 255, 15):
    d.contrast(uint8(c))
    sleepMs(60)
  d.contrast(255)
  d.clear()
  d.text("POWER OFF/ON", centerX("POWER OFF/ON"), 28, 1)
  d.show()
  sleepMs(800)
  d.powerOff()
  sleepMs(1000)
  d.powerOn()
  sleepMs(pause)

proc testUtils() =
  title("UTILS")
  d.clear()
  d.vline(d.width div 2, 0, d.height, 1)  # middle line: the texts must be symmetric
  d.centerText("HH", 2)
  d.centerText("centered", 14)
  d.centerText("BIG", 26, size=2)
  d.centerText("font test", 46, charType="test")
  sleepMs(pause*2)
  d.clear()
  d.shiftTextDx("-> right", 10, 4, speed=3)     # from x=10 to the right edge
  d.shiftTextSx("left <-", d.width-20, 20, speed=3)
  d.crossText("crossing!", 36, speed=3)          # enters on the left, exits on the right
  d.shiftCenterText("center", 52, speed=3)
  sleepMs(pause)
  d.clear()
  d.screenSaver()
  sleepMs(pause)

proc testCustom() =
  title("CUSTOM")
  d.clear()
  d.text("my font: o*o", 2, 2, 1, font = myFont)
  d.text("std font: o*o", 2, 12, 1)               # back to std automatically
  d.text("mine x2", 2, 24, 1, font = myFont, size = 2)
  for i in 0..5:
    d.image(4 + i*12, 46, 1, img = heart)
  d.image(90, 44, 1, img = smile)
  d.image(110, 44, 1, img = smile)
  d.image(d.width-4, 30, 1, img = smile)          # clipped on the edge
  d.show()
  sleepMs(pause*2)

# ---------------- endless loop ----------------
var lap = 1
while true:
  echo "===== lap ", lap, " ====="
  d.clear()
  d.text("SSD1306 TEST", centerX("SSD1306 TEST"), 8, 1)
  d.text("fb " & frameBufferVer, centerX("fb " & frameBufferVer), 24, 1)
  d.text("drv " & ssd1306Ver, centerX("drv " & ssd1306Ver), 34, 1)
  d.text("lap " & $lap, centerX("lap " & $lap), 50, 1)
  d.show()
  sleepMs(pause)
  testPixel()
  testLines()
  testRects()
  testCircles()
  testText()
  testImages()
  testRotations()
  testCommands()
  testUtils()
  testCustom()
  lap += 1
