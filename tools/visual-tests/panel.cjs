// Crop a native PNG using the calibration panel's opaque black perimeter.
'use strict'
const fs = require('node:fs')
const assert = require('node:assert/strict')

async function extractPanel(page, filename, width, height) {
  const tolerance = 3
  const maxBytes = 16 * 1024 * 1024
  assert(Number.isInteger(width) && width > tolerance && Number.isInteger(height) &&
    height > tolerance, 'Invalid calibration panel dimensions')
  const fd = fs.openSync(filename, 'r')
  let bytes
  try {
    const stat = fs.fstatSync(fd)
    assert(stat.isFile() && stat.size >= 24 && stat.size <= maxBytes, 'Invalid native PNG file size')
    bytes = Buffer.alloc(stat.size)
    assert(fs.readSync(fd, bytes, 0, bytes.length, 0) === bytes.length, 'Incomplete native PNG')
  } finally {
    fs.closeSync(fd)
  }
  assert(bytes.subarray(0, 8).equals(Buffer.from('89504e470d0a1a0a', 'hex')) &&
    bytes.toString('ascii', 12, 16) === 'IHDR', 'Native screenshot must be a PNG')
  const w = bytes.readUInt32BE(16), h = bytes.readUInt32BE(20)
  assert(w > 0 && h > 0 && w <= 8192 && h <= 4320 && w * h <= 16000000,
    'Native PNG raster exceeds size limit')

  return page.evaluate(async ({url,w,h,width,height,tolerance}) => {
    const source = new Image()
    source.src = url
    await source.decode()
    if (source.naturalWidth !== w || source.naturalHeight !== h) throw Error('Unexpected PNG raster dimensions')
    const canvas = document.createElement('canvas')
    canvas.width = w
    canvas.height = h
    const ctx = canvas.getContext('2d')
    ctx.drawImage(source, 0, 0)
    const pixels = ctx.getImageData(0, 0, w, h).data
    const black = (x,y) => {
      const i = 4 * (y * w + x)
      return pixels[i] === 0 && pixels[i+1] === 0 && pixels[i+2] === 0 && pixels[i+3] === 255
    }
    // Use maximal runs, so a larger flat black region cannot be cropped to fit.
    const runs = (outer,inner,at,size) => {
      const lines = Array.from({length:outer}, () => [])
      for (let i=0; i<outer; i++) {
        let start=0
        for (let j=0; j<=inner; j++) {
          if (j === inner || !at(i,j)) {
            if (Math.abs(j-start-size) <= tolerance) lines[i].push([start,j])
            start=j+1
          }
        }
      }
      return lines
    }
    const columns = runs(w,h,black,height)
    const rows = runs(h,w,(y,x)=>black(x,y),width)
    const candidates = new Map()
    for (let y=0; y<h; y++) {
      for (const [left,right] of rows[y]) {
        for (const [top,bottom] of columns[left]) {
          if (y<top || y>=bottom ||
            !columns[right-1].some(([t,b])=>t===top && b===bottom)) continue
          let perimeter=true
          for (let x=left; x<right; x++) {
            if (!black(x,top) || !black(x,bottom-1)) { perimeter=false; break }
          }
          if (perimeter) {
            const crop=[left,top,right-left,bottom-top]
            candidates.set(crop.join(','),crop)
            if (candidates.size>1) throw Error('Ambiguous native calibration panel')
          }
        }
      }
    }
    if (candidates.size!==1) throw Error('Native calibration panel missing or wrong size')
    const [left,top,cropWidth,cropHeight]=candidates.values().next().value
    const output=document.createElement('canvas')
    output.width=cropWidth
    output.height=cropHeight
    output.getContext('2d').drawImage(canvas,left,top,cropWidth,cropHeight,0,0,cropWidth,cropHeight)
    return output.toDataURL('image/png')
  }, {url:'data:image/png;base64,'+bytes.toString('base64'),w,h,width,height,tolerance})
}

module.exports={extractPanel}
