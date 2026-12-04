# Usage: ruby cut.rb input.bmp out.png x0 y0 x1 y1 [trim=1] [margin=8] [filt=1] [deglow=0]
# Wycina prostokąt z BMP 24-bit (sips), kluczuje zieleń do przezroczystości (z despill), przycina do treści, zapisuje PNG RGBA.
require 'zlib'
inp, out, x0, y0, x1, y1, trim, margin, filt, deglow = ARGV; filt = (filt || "1") == "1"; deglow = deglow == "1"
x0, y0, x1, y1 = [x0, y0, x1, y1].map(&:to_i); trim = (trim || '1') == '1'; margin = (margin || '8').to_i
d = File.binread(inp)
off = d[10,4].unpack1('V'); w = d[18,4].unpack1('l<'); h = d[22,4].unpack1('l<'); bpp = d[28,2].unpack1('v')
raise "bpp #{bpp}" unless bpp == 24 || bpp == 32
bp = bpp / 8; stride = ((w * bp + 3) / 4) * 4; topdown = h < 0; h = h.abs
x0 = [x0, 0].max; y0 = [y0, 0].max; x1 = [x1, w].min; y1 = [y1, h].min
cw = x1 - x0; ch = y1 - y0
px = Array.new(cw * ch * 4, 0)
LO, HI = 28, 90
ch.times do |j|
  sy = y0 + j; row = topdown ? sy : (h - 1 - sy)
  bytes = d.byteslice(off + row * stride + x0 * bp, cw * bp).unpack('C*')
  cw.times do |i|
    b = bytes[i*bp]; g = bytes[i*bp+1]; r = bytes[i*bp+2]
    m = r > b ? r : b; dd = g - m
    a = dd <= LO ? 255 : (dd >= HI ? 0 : (255 * (HI - dd) / (HI - LO)))
    g = m + 6 if dd > 6 && a > 0          # despill: zabierz zieloną poświatę
    if deglow && a > 0 && g >= r - 12 && b < g * 0.8 then a = (a * [[(r - g + 12) / 30.0, 0].max, 1].min).to_i end   # żółto-zielona poświata wokół postaci
    k = (j * cw + i) * 4
    px[k] = r; px[k+1] = g; px[k+2] = b; px[k+3] = a
  end
end
# odfiltruj obce kawałki: składowe dotykające krawędzi pola (poza największą) i drobne plamki
n = cw * ch; lab = Array.new(n, 0); sizes = [0]; edge = [false]; cur = 0
n.times do |p0|
  next if lab[p0] != 0 || px[p0*4+3] <= 40
  cur += 1; lab[p0] = cur; st = [p0]; sz = 0; e = false
  until st.empty?
    p = st.pop; sz += 1; x = p % cw; y = p / cw
    e = true if x == 0 || y == 0 || x == cw-1 || y == ch-1
    st << p-1 if x > 0 && lab[p-1] == 0 && px[(p-1)*4+3] > 40 && (lab[p-1] = cur)
    st << p+1 if x < cw-1 && lab[p+1] == 0 && px[(p+1)*4+3] > 40 && (lab[p+1] = cur)
    st << p-cw if y > 0 && lab[p-cw] == 0 && px[(p-cw)*4+3] > 40 && (lab[p-cw] = cur)
    st << p+cw if y < ch-1 && lab[p+cw] == 0 && px[(p+cw)*4+3] > 40 && (lab[p+cw] = cur)
  end
  sizes << sz; edge << e
end
if cur > 0 && filt
  big = (1..cur).max_by { |l| sizes[l] }
  ds = Array.new(cur + 1, false); nd = 0
  (1..cur).each { |l| if l != big && (edge[l] || sizes[l] < 25) then ds[l] = true; nd += 1 end }
  n.times { |p| px[p*4+3] = 0 if ds[lab[p]] } if nd > 0
  STDERR.puts "  skladowe: #{cur}, usuniete: #{nd}"
end
bx0, by0, bx1, by1 = 0, 0, cw, ch
if trim
  bx0 = cw; by0 = ch; bx1 = -1; by1 = -1
  ch.times { |j| cw.times { |i| if px[(j*cw+i)*4+3] > 40 then bx0 = i if i < bx0; bx1 = i if i > bx1; by0 = j if j < by0; by1 = j if j > by1 end } }
  raise "empty" if bx1 < 0
  bx0 = [bx0 - margin, 0].max; by0 = [by0 - margin, 0].max; bx1 = [bx1 + margin + 1, cw].min; by1 = [by1 + margin + 1, ch].min
end
ow = bx1 - bx0; oh = by1 - by0
raw = String.new(capacity: (ow * 4 + 1) * oh)
oh.times { |j| raw << "\0"; s = ((by0 + j) * cw + bx0) * 4; raw << px[s, ow * 4].pack('C*') }
chunk = ->(t, data) { [data.bytesize].pack('N') + t + data + [Zlib.crc32(t + data)].pack('N') }
png = "\x89PNG\r\n\x1a\n".b + chunk.('IHDR', [ow, oh, 8, 6, 0, 0, 0].pack('NNCCCCC')) + chunk.('IDAT', Zlib::Deflate.deflate(raw, 9)) + chunk.('IEND', '')
File.binwrite(out, png)
puts "#{File.basename(out)} #{ow}x#{oh} (z #{x0+bx0},#{y0+by0})"
