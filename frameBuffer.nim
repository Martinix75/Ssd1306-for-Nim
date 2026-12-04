#[
  frameBuffer.nim - Generic monochrome framebuffer for displays, written in Nim
  ---------------------------------------------------------------------------
  Description : Drawing in RAM for 1 bit-per-pixel displays organised in pages
                (8 vertical pixels per byte, as SSD1306 / SH1106): pixels, lines,
                rectangles, circles, text (5x8 fonts) and bitmap images, with
                clipping and 4 rotations. The display driver only has to send
                the buffer to the hardware.
                Originally a port of framebuf.py (Damien P. George, Tony DiCola).
  Target      : Raspberry Pi Pico / Pico 2 (RP2040, RP2350) - pure Nim, no hardware access
  Depends     : font5x8.nim, images.nim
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

## Generic monochrome framebuffer: draws characters, geometric shapes and images
## into a byte buffer organised in pages (bit 0 of each byte = top pixel).
##
## Coordinates are *logical*: they take `fbRotation` into account
## (0 = normal, 1 = 90°, 2 = 180°, 3 = 270°). Everything outside the display is clipped.

import font5x8
import images
export font5x8, images

const frameBufferVer* = "1.0.0"

type
  Framebuffer* = ref object of RootObj
    fbWidth*, fbHeight*, fbStride*: int  ## physical size in pixels; stride = bytes per page
    fbOffset*: int                       ## index of the first pixel byte in fbBuff (e.g. 1 if fbBuff[0] is a control byte)
    xSizeFont*, ySizeFont*: int          ## size of the current font (5 x 8)
    xSizeImg*, ySizeImg*: int            ## size of the current named image
    fbRotation*: uint8                   ## 0 = normal, 1 = 90°, 2 = 180°, 3 = 270°
    fbBuff*: seq[byte]                   ## the buffer sent to the display
    fbFont*: array[0..95, array[0..4, byte]]  ## current font (characters 32..127)
    fbImg*: seq[uint]                    ## current named image (one value per column)
    fbFontName: string                   ## cache: name of the loaded font
    fbImgName: string                    ## cache: name of the loaded image

# ---------- Private procedures ----------
proc toPhys(self: Framebuffer; x, y: int): tuple[x, y: int] {.inline.}
proc setPixelFb(self: Framebuffer; x, y, color: int)
proc fillFb(self: Framebuffer; color: int)
proc fillRectD1(self: Framebuffer; x, y, width, height, color: int)
proc fillRect(self: Framebuffer; x, y, width, height, color: int)
proc drawChar(self: Framebuffer; dcChar: char; x, y, color, txHeight: int; size=1)
proc drawImage(self: Framebuffer; xPos, yPos, color: int)
proc drawImgData(self: Framebuffer; columns: openArray[uint]; width, height, xPos, yPos, color: int)
# ---------- Public procedures ----------
proc widthFb*(self: Framebuffer): int
proc heightFb*(self: Framebuffer): int
proc pixelFb*(self: Framebuffer; x, y, color: int)
proc getPixelFb*(self: Framebuffer; x, y: int): int
proc clearFb*(self: Framebuffer; color=0)
proc rectFb*(self: Framebuffer; x, y, width, height, color: int; fill=false)
proc hlineFb*(self: Framebuffer; x, y, width, color: int)
proc vlineFb*(self: Framebuffer; x, y, height, color: int)
proc lineFb*(self: Framebuffer; xStr, yStr, xEnd, yEnd, color: int)
proc circleFb*(self: Framebuffer; xCenter, yCenter, radius, color: int; fill=false)
proc textFb*(self: Framebuffer; text: string; x, y, color: int; charType="std"; size=1; direct=true)
proc textFb*(self: Framebuffer; text: string; x, y, color: int; font: FontData; size=1)
proc loadCharsFb*(self: Framebuffer; charType="std")
proc loadImageFb*(self: Framebuffer; nameImg="img1")
proc imageFb*(self: Framebuffer; x, y, color: int; nameImg="img1"; direct=true)
proc imageFb*(self: Framebuffer; x, y, color: int; img: ImageDisplay)

proc cMemset(dest: pointer; c: cint; n: csize_t) {.importc: "memset", header: "<string.h>".}

# ======================= coordinates =======================

proc toPhys(self: Framebuffer; x, y: int): tuple[x, y: int] {.inline.} =
  # logical (rotated) coordinates -> physical coordinates of the display
  case self.fbRotation
  of 1: result = (self.fbWidth-1-y, x)
  of 2: result = (self.fbWidth-1-x, self.fbHeight-1-y)
  of 3: result = (y, self.fbHeight-1-x)
  else: result = (x, y)

proc widthFb*(self: Framebuffer): int =
  ## Width in pixels as seen by the drawing procedures (rotation included).
  result = if self.fbRotation in {1'u8, 3'u8}: self.fbHeight else: self.fbWidth

proc heightFb*(self: Framebuffer): int =
  ## Height in pixels as seen by the drawing procedures (rotation included).
  result = if self.fbRotation in {1'u8, 3'u8}: self.fbWidth else: self.fbHeight

# ======================= pixels =======================

proc setPixelFb(self: Framebuffer; x, y, color: int) =
  # physical coordinates, no checks
  let index = self.fbOffset + (y shr 3)*self.fbStride + x
  let mask = 1'u8 shl (y and 0x07)
  if color != 0:
    self.fbBuff[index] = self.fbBuff[index] or mask
  else:
    self.fbBuff[index] = self.fbBuff[index] and not mask

proc pixelFb*(self: Framebuffer; x, y, color: int) =
  ## Light (color=1) or turn off (color=0) a single pixel.
  ## Points outside the display are ignored.
  let p = self.toPhys(x, y)
  if p.x < 0 or p.x >= self.fbWidth or p.y < 0 or p.y >= self.fbHeight:
    return
  self.setPixelFb(p.x, p.y, color)

proc getPixelFb*(self: Framebuffer; x, y: int): int =
  ## Read a pixel: returns 1 (on), 0 (off) or -1 if (x, y) is outside the display.
  let p = self.toPhys(x, y)
  if p.x < 0 or p.x >= self.fbWidth or p.y < 0 or p.y >= self.fbHeight:
    return -1
  let index = self.fbOffset + (p.y shr 3)*self.fbStride + p.x
  result = int((self.fbBuff[index] shr (p.y and 0x07)) and 0x01)

# ======================= fill / rectangles / lines =======================

proc fillFb(self: Framebuffer; color: int) =
  let fill = if color != 0: 0xFF else: 0x00
  let nBytes = len(self.fbBuff) - self.fbOffset
  if nBytes > 0:
    cMemset(self.fbBuff[self.fbOffset].addr, cint(fill), csize_t(nBytes))

proc clearFb*(self: Framebuffer; color=0) =
  ## Clear the whole buffer (color=0, default) or light it completely (color=1).
  self.fillFb(color)

proc fillRectD1(self: Framebuffer; x, y, width, height, color: int) =
  # physical coordinates, already clipped. Works one page (8 rows) at a time.
  var frY = y
  let yStop = y + height
  while frY < yStop:
    let bitStart = frY and 0x07
    let bitEnd = min(8, bitStart + (yStop - frY))
    let mask = uint8((0xFF shl bitStart) and (0xFF shr (8 - bitEnd)))
    let index = self.fbOffset + (frY shr 3)*self.fbStride + x
    if color != 0:
      for i in index ..< index+width:
        self.fbBuff[i] = self.fbBuff[i] or mask
    else:
      for i in index ..< index+width:
        self.fbBuff[i] = self.fbBuff[i] and not mask
    frY += bitEnd - bitStart

proc fillRect(self: Framebuffer; x, y, width, height, color: int) =
  self.rectFb(x=x, y=y, width=width, height=height, color=color, fill=true)

proc rectFb*(self: Framebuffer; x, y, width, height, color: int; fill=false) =
  ## Draw a rectangle (outline, or filled with `fill=true`).
  ##
  ## - *x*, *y*: top-left corner.
  ## - *width*, *height*: size in pixels.
  ## - *color*: 1 lights the pixels, 0 turns them off.
  ## - *fill*: false = outline only, true = filled.
  if fill == false:
    # outline = 4 filled lines, each one clipped on its own
    if width < 1 or height < 1:
      return
    self.rectFb(x=x, y=y, width=width, height=1, color=color, fill=true)
    self.rectFb(x=x, y=y+height-1, width=width, height=1, color=color, fill=true)
    self.rectFb(x=x, y=y, width=1, height=height, color=color, fill=true)
    self.rectFb(x=x+width-1, y=y, width=1, height=height, color=color, fill=true)
    return
  var
    rX = x
    rY = y
    rWidth = width
    rHeight = height
  if self.fbRotation == 1:
    rX = self.fbWidth-y-height
    rY = x
    rWidth = height; rHeight = width
  elif self.fbRotation == 2:
    rX = self.fbWidth-x-width
    rY = self.fbHeight-y-height
  elif self.fbRotation == 3:
    rX = y
    rY = self.fbHeight-x-width
    rWidth = height; rHeight = width
  if rWidth < 1 or rHeight < 1 or (rX+rWidth) <= 0 or (rY+rHeight) <= 0 or
     rY >= self.fbHeight or rX >= self.fbWidth:
    return  # completely outside the display
  let xEnd = min(self.fbWidth-1, rX+rWidth-1)
  let yEnd = min(self.fbHeight-1, rY+rHeight-1)
  rX = max(rX, 0)
  rY = max(rY, 0)
  self.fillRectD1(x=rX, y=rY, width=xEnd-rX+1, height=yEnd-rY+1, color=color)

proc hlineFb*(self: Framebuffer; x, y, width, color: int) =
  ## Horizontal line from (x, y), *width* pixels long.
  self.rectFb(x=x, y=y, width=width, height=1, color=color, fill=true)

proc vlineFb*(self: Framebuffer; x, y, height, color: int) =
  ## Vertical line from (x, y), *height* pixels long.
  self.rectFb(x=x, y=y, width=1, height=height, color=color, fill=true)

proc lineFb*(self: Framebuffer; xStr, yStr, xEnd, yEnd, color: int) =
  ## Line in any direction from (xStr, yStr) to (xEnd, yEnd), both ends included
  ## (Bresenham, integer only).
  var
    lX = xStr
    lY = yStr
    err: int
  let
    dX = abs(xEnd-xStr)
    dY = abs(yEnd-yStr)
    sX = if xStr > xEnd: -1 else: 1
    sY = if yStr > yEnd: -1 else: 1
  if dY == 0:
    self.hlineFb(x=min(xStr, xEnd), y=yStr, width=dX+1, color=color)
    return
  if dX == 0:
    self.vlineFb(x=xStr, y=min(yStr, yEnd), height=dY+1, color=color)
    return
  if dX > dY:
    err = dX div 2
    while lX != xEnd:
      self.pixelFb(x=lX, y=lY, color=color)
      err -= dY
      if err < 0:
        lY += sY
        err += dX
      lX += sX
  else:
    err = dY div 2
    while lY != yEnd:
      self.pixelFb(x=lX, y=lY, color=color)
      err -= dX
      if err < 0:
        lX += sX
        err += dY
      lY += sY
  self.pixelFb(x=lX, y=lY, color=color)

# ======================= circles =======================

proc circleFb*(self: Framebuffer; xCenter, yCenter, radius, color: int; fill=false) =
  ## Circle with center (xCenter, yCenter) and the given radius (midpoint algorithm).
  ## With `fill=true` the circle is filled.
  if radius < 0:
    return
  var
    f = 1 - radius
    ddFx = 1
    ddFy = -2 * radius
    x = 0
    y = radius
  if fill:
    self.vlineFb(x=xCenter, y=yCenter-radius, height=2*radius+1, color=color)
  else:
    self.pixelFb(xCenter, yCenter+radius, color)
    self.pixelFb(xCenter, yCenter-radius, color)
    self.pixelFb(xCenter+radius, yCenter, color)
    self.pixelFb(xCenter-radius, yCenter, color)
  while x < y:
    if f >= 0:
      y -= 1
      ddFy += 2
      f += ddFy
    x += 1
    ddFx += 2
    f += ddFx
    if fill:
      self.vlineFb(x=xCenter+x, y=yCenter-y, height=2*y+1, color=color)
      self.vlineFb(x=xCenter-x, y=yCenter-y, height=2*y+1, color=color)
      self.vlineFb(x=xCenter+y, y=yCenter-x, height=2*x+1, color=color)
      self.vlineFb(x=xCenter-y, y=yCenter-x, height=2*x+1, color=color)
    else:
      self.pixelFb(xCenter+x, yCenter+y, color)
      self.pixelFb(xCenter-x, yCenter+y, color)
      self.pixelFb(xCenter+x, yCenter-y, color)
      self.pixelFb(xCenter-x, yCenter-y, color)
      self.pixelFb(xCenter+y, yCenter+x, color)
      self.pixelFb(xCenter-y, yCenter+x, color)
      self.pixelFb(xCenter+y, yCenter-x, color)
      self.pixelFb(xCenter-y, yCenter-x, color)

# ======================= text =======================

proc loadCharsFb*(self: Framebuffer; charType="std") =
  ## Load a font of the library by name ("std", "test"). Reloads only if the name changes.
  if charType == self.fbFontName:
    return
  let loadFont = initChar(charType)
  self.fbFont = loadFont.byteChar
  self.xSizeFont = loadFont.xSize
  self.ySizeFont = loadFont.ySize
  self.fbFontName = charType

proc drawChar(self: Framebuffer; dcChar: char; x, y, color, txHeight: int; size=1) =
  var dcIndexFont = ord(dcChar) - 32
  if dcIndexFont < 0 or dcIndexFont > high(self.fbFont):
    dcIndexFont = high(self.fbFont)  # unknown character -> last glyph (box)
  if size == 1 and self.fbRotation == 0 and txHeight == 8 and x >= 0 and y >= 0 and
     x+self.xSizeFont <= self.fbWidth and y+8 <= self.fbHeight:
    # fast path: each font column is already a vertical byte, written straight into
    # the buffer (split on two pages when y is not a multiple of 8)
    let shift = y and 0x07
    var index = self.fbOffset + (y shr 3)*self.fbStride + x
    for charX in 0 ..< self.xSizeFont:
      let dcLine = uint16(self.fbFont[dcIndexFont][charX]) shl shift
      let lowPart = uint8(dcLine and 0xFF)
      let highPart = uint8(dcLine shr 8)
      if color != 0:
        self.fbBuff[index] = self.fbBuff[index] or lowPart
        if highPart != 0:
          self.fbBuff[index+self.fbStride] = self.fbBuff[index+self.fbStride] or highPart
      else:
        self.fbBuff[index] = self.fbBuff[index] and not lowPart
        if highPart != 0:
          self.fbBuff[index+self.fbStride] = self.fbBuff[index+self.fbStride] and not highPart
      index += 1
    return
  # general path: rotation, size > 1, characters on the edges
  for charX in 0 ..< self.xSizeFont:
    let dcLine = self.fbFont[dcIndexFont][charX]
    for charY in 0 ..< txHeight:
      if ((dcLine shr charY) and 0x1) == 1:
        if size == 1:
          self.pixelFb(x=x+charX, y=y+charY, color=color)
        else:
          self.fillRect(x=x+charX*size, y=y+charY*size, width=size, height=size, color=color)

proc textFb*(self: Framebuffer; text: string; x, y, color: int; charType="std"; size=1; direct=true) =
  ## Print a string; "\n" starts a new line under the first one.
  ##
  ## - *text*: string to print (characters 32..127; others are drawn as a box).
  ## - *x*, *y*: top-left corner of the first character.
  ## - *color*: 1 lights the pixels, 0 turns them off (to erase a text, write it again with 0).
  ## - *charType*: name of a font of the library ("std", "test").
  ## - *size*: integer magnification (1 = 5x8 pixels, 2 = 10x16 ...).
  ## - *direct*: true = load *charType* first; false = use the font already loaded.
  if direct == true:
    self.loadCharsFb(charType)
  let
    fraWidth = self.widthFb()
    fraHeight = self.heightFb()
    txHeight = self.ySizeFont
    stepX = (self.xSizeFont+1)*size  # character + 1 column of space
    charW = self.xSizeFont*size
    charH = txHeight*size
  var
    tY = y
    column = 0
  for charFor in text:
    if charFor == '\n':
      tY += charH
      column = 0
      continue
    let xChar = x + column*stepX
    column += 1
    if xChar+charW > 0 and xChar < fraWidth and tY+charH > 0 and tY < fraHeight:
      self.drawChar(dcChar=charFor, x=xChar, y=tY, color=color, txHeight=txHeight, size=size)

proc textFb*(self: Framebuffer; text: string; x, y, color: int; font: FontData; size=1) =
  ## Print a string with a font defined in your own program (see `FontData`, `setChar`).
  ## Example: `d.text("Ciao", 0, 0, 1, font = myFont)`
  self.fbFont = font
  self.xSizeFont = 5
  self.ySizeFont = 8
  self.fbFontName = ""  # the next text(charType=...) reloads its own font
  self.textFb(text=text, x=x, y=y, color=color, size=size, direct=false)

# ======================= images =======================

proc loadImageFb*(self: Framebuffer; nameImg="img1") =
  ## Load an image of the library by name. Reloads only if the name changes.
  if nameImg == self.fbImgName:
    return
  let loadImage = initImg(nameImg = nameImg)
  self.fbImg = loadImage.byteImg
  self.xSizeImg = loadImage.xSizeImg
  self.ySizeImg = loadImage.ySizeImg
  self.fbImgName = nameImg

proc drawImgData(self: Framebuffer; columns: openArray[uint]; width, height, xPos, yPos, color: int) =
  for byteImg in 0 ..< min(width, len(columns)):
    let column = columns[byteImg]
    if column == 0:
      continue
    for row in 0 ..< height:
      if ((column shr row) and 0x01) == 1:
        self.pixelFb(x=xPos+byteImg, y=yPos+row, color=color)

proc drawImage(self: Framebuffer; xPos, yPos, color: int) =
  self.drawImgData(self.fbImg, self.xSizeImg, self.ySizeImg, xPos, yPos, color)

proc imageFb*(self: Framebuffer; x, y, color: int; nameImg="img1"; direct=true) =
  ## Draw an image of the library (images.nim) by name, top-left corner in (x, y).
  ## The part outside the display is clipped. *direct* is kept for compatibility.
  self.loadImageFb(nameImg=nameImg)
  self.drawImage(xPos=x, yPos=y, color=color)

proc imageFb*(self: Framebuffer; x, y, color: int; img: ImageDisplay) =
  ## Draw an image defined in your own program with `makeImg`.
  ## Example: `const heart = makeImg([0x0C'u, 0x1E, 0x3C, 0x1E, 0x0C], rows = 6)`
  ## then `d.image(10, 10, 1, img = heart)`
  self.drawImgData(img.byteImg, img.xSizeImg, img.ySizeImg, x, y, color)
