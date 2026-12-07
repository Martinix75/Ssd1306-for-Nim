#[
  ssd1306.nim - Driver for SSD1306 OLED displays (I2C), written in Nim
  ---------------------------------------------------------------------
  Description : Driver for monochrome OLED displays with the SSD1306 controller
                (128x64, 128x32, 64x48 ...) connected via I2C. Drawing is done
                in RAM by frameBuffer.nim; show() sends the buffer to the display.
  Target      : Raspberry Pi Pico / Pico 2 (RP2040, RP2350)
  Depends     : picostdlib >= 0.4.0 (https://github.com/Martinix75/picostdlib),
                frameBuffer.nim, font5x8.nim, images.nim
  Bus         : I2C (address 0x3C, or 0x3D on some modules), up to 400 kHz
  Datasheet   : https://cdn-shop.adafruit.com/datasheets/SSD1306.pdf
  Version     : 1.0.1
  Tested      : RP2040 + SSD1306 128x64 and 128x32 (I2C), Nim 2.2.x, picostdlib 0.4.x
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

## Driver for SSD1306 OLED displays (I2C).
##
## All drawing procedures work in RAM: nothing appears on the display until `show()`.

import picostdlib/hardware/i2c
import frameBuffer
export frameBuffer

const
  ssd1306Ver* = "1.0.1"
  setContrast = 0x81
  setEntireOn = 0xA4
  setNormInv = 0xA6
  setDisp = 0xAE
  setMemAddr = 0x20
  setPageStart = 0xB0
  setDispStartLine = 0x40
  setSegRemap = 0xA0
  setMuxRatio = 0xA8
  setComOutDir = 0xC0
  setDispOffset = 0xD3
  setComPinCfg = 0xDA
  setDispClkDiv = 0xD5
  setPrecharge = 0xD9
  setVcomDesel = 0xDB
  setChargePump = 0x8D

type
  SSD1306I2C* = ref object of FrameBuffer
    i2c: ptr I2cInst
    lcdAdd: uint8
    pages: int
    externalVcc: bool
    temp: array[0..1, byte]
    pageBuf: seq[byte]   # 0x40 + one page, used by show()

# ---------- Private procedures ----------
proc initDisplay(self: SSD1306I2C)
proc writeCmd(self: SSD1306I2C; cmd: uint8)
proc writeCmds(self: SSD1306I2C; cmds: openArray[int])
# ---------- Public procedures ----------
proc newSsd1306I2C*(i2c: ptr I2cInst; lcdAdd: uint8; width, height: int; externalVcc=false; rotation=0): SSD1306I2C
proc powerOff*(self: SSD1306I2C)
proc powerOn*(self: SSD1306I2C)
proc contrast*(self: SSD1306I2C; contrast: uint8)
proc invert*(self: SSD1306I2C; invert: uint8)
proc show*(self: SSD1306I2C)
proc clear*(self: SSD1306I2C; color=0)
proc width*(self: SSD1306I2C): int
proc height*(self: SSD1306I2C): int
proc pixel*(self: SSD1306I2C; x, y, color: int)
proc getPixel*(self: SSD1306I2C; x, y: int): int
proc rect*(self: SSD1306I2C; x, y, width, height, color: int; fill=false)
proc line*(self: SSD1306I2C; xStr, yStr, xEnd, yEnd, color: int)
proc hline*(self: SSD1306I2C; x, y, width, color: int)
proc vline*(self: SSD1306I2C; x, y, height, color: int)
proc circle*(self: SSD1306I2C; xCenter, yCenter, radius, color: int; fill=false)
proc text*(self: SSD1306I2C; text: string; x, y, color: int; charType="std"; size=1; direct=true)
proc text*(self: SSD1306I2C; text: string; x, y, color: int; font: FontData; size=1)
proc loadChars*(self: SSD1306I2C; charType="std")
proc loadImage*(self: SSD1306I2C; nameImg="img1")
proc image*(self: SSD1306I2C; x, y, color: int; nameImg="img1"; direct=true)
proc image*(self: SSD1306I2C; x, y, color: int; img: ImageDisplay)

# ======================= creation and low level =======================

proc newSsd1306I2C*(i2c: ptr I2cInst; lcdAdd: uint8; width, height: int; externalVcc=false; rotation=0): SSD1306I2C =
  ## Create and initialise the display (the I2C block must already be initialised).
  ##
  ## - *i2c*: I2C block the display is connected to (`i2c0` or `i2c1`).
  ## - *lcdAdd*: I2C address of the display (usually 0x3C, sometimes 0x3D).
  ## - *width*, *height*: size in pixels (128x64, 128x32, 64x48 ...).
  ## - *externalVcc*: true only if the panel is powered by an external VCC (default false).
  ## - *rotation*: 0 = normal, 1 = 90°, 2 = 180°, 3 = 270° (can be changed later with `fbRotation`).
  let pagesInit = height div 8
  let nBytes = pagesInit*width+1
  var bufInit = newSeq[uint8](nBytes)
  bufInit[0] = byte(0x40)  # I2C control byte: "the following bytes are display data"
  result = SSD1306I2C(i2c: i2c, lcdAdd: lcdAdd, fbBuff: bufInit, fbWidth: width, fbHeight: height,
                      pages: pagesInit, fbRotation: uint8(rotation and 0x03), fbStride: width,
                      fbOffset: 1, externalVcc: externalVcc)
  result.pageBuf = newSeq[byte](width+1)
  result.pageBuf[0] = 0x40
  result.initDisplay()

proc initDisplay(self: SSD1306I2C) =
  self.loadCharsFb()
  self.writeCmds([setDisp or 0x00,          # display off
                  setMemAddr, 0x02,         # page addressing (supported by every chip)
                  setDispStartLine or 0x00,
                  setSegRemap or 0x01,      # column 127 mapped to SEG0
                  setMuxRatio, self.fbHeight-1,
                  setComOutDir or 0x08,     # scan from COM[N] to COM0
                  setDispOffset, 0x00,
                  setComPinCfg, (if self.fbWidth > 2*self.fbHeight: 0x02 else: 0x12),
                  setDispClkDiv, 0x80,
                  setPrecharge, (if self.externalVcc: 0x22 else: 0xF1),
                  setVcomDesel, 0x30,
                  setContrast, 0xFF,
                  setEntireOn,              # output follows RAM content
                  setNormInv,               # not inverted
                  setChargePump, (if self.externalVcc: 0x10 else: 0x14),
                  setDisp or 0x01])         # display on
  self.clear(0)
  self.show()

proc writeCmd(self: SSD1306I2C; cmd: uint8) =
  self.temp[0] = 0x80  # control byte: one command
  self.temp[1] = cmd
  discard writeBlocking(self.i2c, self.lcdAdd.I2cAddress, self.temp[0].addr,
                        csize_t(self.temp.len()), false)

proc writeCmds(self: SSD1306I2C; cmds: openArray[int]) =
  # several commands in one I2C transaction (control byte 0x00 = "all commands")
  var buf: array[32, uint8]
  assert cmds.len < buf.len, "writeCmds: too many commands"
  buf[0] = 0x00
  for i, cmd in cmds:
    buf[i+1] = uint8(cmd and 0xFF)
  discard writeBlocking(self.i2c, self.lcdAdd.I2cAddress, buf[0].addr, csize_t(cmds.len+1), false)

# ======================= display commands =======================

proc powerOff*(self: SSD1306I2C) =
  ## Turn the display off (the RAM content is kept).
  self.writeCmd(uint8(setDisp or 0x00))

proc powerOn*(self: SSD1306I2C) =
  ## Turn the display on again.
  self.writeCmd(uint8(setDisp or 0x01))

proc contrast*(self: SSD1306I2C; contrast: uint8) =
  ## Set the brightness: 0 (min) .. 255 (max).
  self.writeCmds([setContrast, int(contrast)])

proc invert*(self: SSD1306I2C; invert: uint8) =
  ## 1 = inverted colours (done by the display, the buffer does not change), 0 = normal.
  self.writeCmd(uint8(setNormInv or int(invert and 1)))

proc show*(self: SSD1306I2C) =
  ## Send the buffer to the display: what has been drawn becomes visible.
  # one page at a time ("go to page p, column c", then the data): this works on every
  # SSD1306 and clone, also on chips without horizontal addressing (some 0.91" modules)
  let colStart = if self.fbWidth == 64: 32 else: 0  # 64x48 panels start at column 32
  for p in 0 ..< self.pages:
    self.writeCmds([setPageStart or p, colStart and 0x0F, 0x10 or (colStart shr 4)])
    copyMem(self.pageBuf[1].addr, self.fbBuff[self.fbOffset + p*self.fbStride].addr, self.fbWidth)
    discard writeBlocking(self.i2c, self.lcdAdd.I2cAddress, self.pageBuf[0].addr,
                          csize_t(self.pageBuf.len), false)

# ======================= drawing (see frameBuffer.nim) =======================

proc clear*(self: SSD1306I2C; color=0) =
  ## Clear the buffer (color=0) or light it completely (color=1).
  self.clearFb(color)

proc width*(self: SSD1306I2C): int =
  ## Usable width in pixels (takes the rotation into account).
  self.widthFb()

proc height*(self: SSD1306I2C): int =
  ## Usable height in pixels (takes the rotation into account).
  self.heightFb()

proc pixel*(self: SSD1306I2C; x, y, color: int) =
  ## Light (color=1) or turn off (color=0) a single pixel.
  self.pixelFb(x=x, y=y, color=color)

proc getPixel*(self: SSD1306I2C; x, y: int): int =
  ## Returns 1 (on), 0 (off) or -1 (outside the display).
  self.getPixelFb(x=x, y=y)

proc rect*(self: SSD1306I2C; x, y, width, height, color: int; fill=false) =
  ## Rectangle with top-left corner (x, y); `fill=true` fills it.
  self.rectFb(x=x, y=y, width=width, height=height, color=color, fill=fill)

proc line*(self: SSD1306I2C; xStr, yStr, xEnd, yEnd, color: int) =
  ## Line from (xStr, yStr) to (xEnd, yEnd), any direction.
  self.lineFb(xStr=xStr, yStr=yStr, xEnd=xEnd, yEnd=yEnd, color=color)

proc hline*(self: SSD1306I2C; x, y, width, color: int) =
  ## Horizontal line.
  self.hlineFb(x=x, y=y, width=width, color=color)

proc vline*(self: SSD1306I2C; x, y, height, color: int) =
  ## Vertical line.
  self.vlineFb(x=x, y=y, height=height, color=color)

proc circle*(self: SSD1306I2C; xCenter, yCenter, radius, color: int; fill=false) =
  ## Circle; `fill=true` fills it.
  self.circleFb(xCenter=xCenter, yCenter=yCenter, radius=radius, color=color, fill=fill)

proc text*(self: SSD1306I2C; text: string; x, y, color: int; charType="std"; size=1; direct=true) =
  ## Print *text* with a font of the library ("std", "test"); `size` = integer zoom.
  self.textFb(text=text, x=x, y=y, color=color, charType=charType, size=size, direct=direct)

proc text*(self: SSD1306I2C; text: string; x, y, color: int; font: FontData; size=1) =
  ## Print *text* with your own font, e.g. `d.text("Ciao", 0, 0, 1, font = myFont)`.
  self.textFb(text=text, x=x, y=y, color=color, font=font, size=size)

proc loadChars*(self: SSD1306I2C; charType="std") =
  ## Load a font of the library by name.
  self.loadCharsFb(charType=charType)

proc loadImage*(self: SSD1306I2C; nameImg="img1") =
  ## Load an image of the library by name.
  self.loadImageFb(nameImg=nameImg)

proc image*(self: SSD1306I2C; x, y, color: int; nameImg="img1"; direct=true) =
  ## Draw an image of the library (images.nim) by name.
  self.imageFb(x=x, y=y, color=color, nameImg=nameImg, direct=direct)

proc image*(self: SSD1306I2C; x, y, color: int; img: ImageDisplay) =
  ## Draw your own image, e.g. `d.image(10, 10, 1, img = heart)`.
  self.imageFb(x=x, y=y, color=color, img=img)

when isMainModule:
  # Minimal demo: I2C1 on GP14 (SDA) / GP15 (SCL), display 128x64 at 0x3C.
  # A complete test of every function is in test_ssd1306.nim.
  import picostdlib
  import picostdlib/hardware/gpio
  import picostdlib/pico/[time, stdio]
  stdioInitAll()
  discard i2c1.init(400_000)
  for pin in [Gpio(14), Gpio(15)]:
    pin.setFunction(I2c)
    pin.pullUp()
  let d = newSsd1306I2C(i2c=i2c1, lcdAdd=0x3C, width=128, height=64)
  d.rect(0, 0, d.width, d.height, 1)
  d.text("SSD1306 driver", d.width div 2 - 41, 10, 1)
  d.text("Nim " & ssd1306Ver, d.width div 2 - 26, 22, 1)
  d.circle(d.width div 2, 46, 10, 1, fill=true)
  d.show()
  while true:
    sleepMs(1000)
