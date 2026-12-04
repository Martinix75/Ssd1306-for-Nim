#[
  utilssd1306.nim - Text utilities (centered and moving text) for the ssd1306 library
  ------------------------------------------------------------------------------------
  Description : Centered text, text sliding to the right / left / to the center,
                text crossing the display, a simple screen saver.
  Target      : Raspberry Pi Pico / Pico 2 (RP2040, RP2350)
  Depends     : ssd1306.nim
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

## Text utilities for the ssd1306 library.
##
## The moving-text procedures call `show()` themselves and erase the text by
## writing it again with color 0 (pixels of other drawings under the text are
## erased too). They use the fonts of the library by name (`charType`).

import ssd1306

const utilSsd1306Ver* = "1.0.0"

proc textWidth*(self: SSD1306I2C; text: string; size=1): int =
  ## Width in pixels of *text* on the display (the last character has no trailing space).
  if text.len == 0: return 0
  result = (text.len*(self.xSizeFont+1) - 1)*size

proc centerXText*(self: SSD1306I2C; text: string; size=1): int =
  ## X position that centers *text* horizontally (rotation included).
  result = (self.width - self.textWidth(text, size)) div 2

proc centerText*(self: SSD1306I2C; text: string; y: int; color=1; charType="std"; size=1) =
  ## Write *text* centered horizontally at height *y*, then show it.
  self.loadChars(charType)
  self.text(text, self.centerXText(text, size), y, color, charType=charType, size=size, direct=true)
  self.show()

proc shiftTextDx*(self: SSD1306I2C; text: string; x, y: int; speed=2; hidden=false; charType="std") =
  ## Move *text* from *x* to the right edge of the display.
  ## *speed* = pixels per step; *hidden* = erase the text at the end.
  self.loadChars(charType)
  let xEnd = self.width - self.textWidth(text)
  for i in countup(x, xEnd, max(speed, 1)):
    self.text(text, i, y, charType=charType, color=1, direct=false)
    self.show()
    self.text(text, i, y, charType=charType, color=0, direct=false)
  self.text(text, xEnd, y, charType=charType, color=1, direct=false)
  self.show()
  if hidden == true:
    self.text(text, xEnd, y, charType=charType, color=0, direct=false)
    self.show()

proc shiftTextSx*(self: SSD1306I2C; text: string; x, y: int; speed=2; hidden=false; charType="std") =
  ## Move *text* from *x* to the left edge of the display.
  ## *speed* = pixels per step; *hidden* = erase the text at the end.
  self.loadChars(charType)
  for step in countdown(x, 0, max(speed, 1)):
    self.text(text, step, y, 1, charType=charType, direct=false)
    self.show()
    self.text(text, step, y, 0, charType=charType, direct=false)
  self.text(text, 0, y, 1, charType=charType, direct=false)
  self.show()
  if hidden == true:
    self.text(text, 0, y, 0, charType=charType, direct=false)
    self.show()

proc crossText*(self: SSD1306I2C; text: string; y: int; speed=2; hidden=false; charType="std") =
  ## *text* enters from the left edge and exits from the right edge.
  ## *hidden* is kept for compatibility: at the end the text is always out of the display.
  self.loadChars(charType)
  for step in countup(-self.textWidth(text), self.width, max(speed, 1)):
    self.text(text, step, y, 1, charType=charType, direct=false)
    self.show()
    self.text(text, step, y, 0, charType=charType, direct=false)
  self.show()

proc shiftCenterText*(self: SSD1306I2C; text: string; y: int; speed=2; charType="std") =
  ## Move *text* from the left edge to the center of the display.
  self.loadChars(charType)
  let setX = self.centerXText(text)
  for i in countup(0, setX, max(speed, 1)):
    self.text(text, i, y, 1, charType=charType, direct=false)
    self.show()
    self.text(text, i, y, 0, charType=charType, direct=false)
  self.text(text, setX, y, 1, charType=charType, direct=false)
  self.show()

proc screenSaver*(self: SSD1306I2C) =
  ## Draw the "iom1" image in the top-left corner and show it.
  self.image(x=3, y=3, color=1, nameImg="iom1")
  self.show()
