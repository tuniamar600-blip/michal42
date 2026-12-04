# Profil: zakresy kolumn (axis=x) lub wierszy (axis=y) zawierających nie-zielone piksele w prostokącie
inp, axis, x0, y0, x1, y1 = ARGV; x0,y0,x1,y1 = [x0,y0,x1,y1].map(&:to_i)
d = File.binread(inp); off = d[10,4].unpack1('V'); w = d[18,4].unpack1('l<'); h = d[22,4].unpack1('l<'); td = h < 0; h = h.abs
stride = ((w*3+3)/4)*4; n = axis == 'x' ? x1-x0 : y1-y0; cnt = Array.new(n, 0)
(y0...y1).each do |y|
  row = td ? y : h-1-y; b = d.byteslice(off+row*stride+x0*3, (x1-x0)*3).unpack('C*')
  (0...(x1-x0)).each { |i| bb=b[i*3]; g=b[i*3+1]; r=b[i*3+2]; m = r>bb ? r : bb
    if g - m < 60 then (axis=='x' ? cnt[i] += 1 : cnt[y-y0] += 1) end }
end
runs = []; s = nil
n.times { |i| on = cnt[i] > 3; if on && !s then s = i elsif !on && s then runs << [s, i] if i - s > 6; s = nil end }
runs << [s, n] if s
puts runs.map { |a,b| "#{a+(axis=='x' ? x0 : y0)}-#{b+(axis=='x' ? x0 : y0)}" }.join('  ')
