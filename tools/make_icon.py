import cairocffi as cairo, math, sys
S=1024; s=cairo.ImageSurface(cairo.FORMAT_RGB24,S,S); c=cairo.Context(s)
bg=cairo.RadialGradient(S*0.3,S*0.25,50,S*0.5,S*0.5,S*0.8)
bg.add_color_stop_rgb(0,0.24,0.16,0.20); bg.add_color_stop_rgb(1,0.055,0.043,0.063)
c.set_source(bg); c.paint()
# glow
g=cairo.RadialGradient(S/2,S*0.56,10,S/2,S*0.56,S*0.45)
g.add_color_stop_rgba(0,0.91,0.72,0.42,0.45); g.add_color_stop_rgba(1,0.91,0.72,0.42,0)
c.set_source(g); c.paint()
# drop shape
cx,cy=S/2,S*0.58; r=S*0.24
c.move_to(cx,cy-r*2.05)
c.curve_to(cx+r*0.25,cy-r*1.35,cx+r,cy-r*0.75,cx+r,cy)
c.arc(cx,cy,r,0,math.pi)
c.curve_to(cx-r,cy-r*0.75,cx-r*0.25,cy-r*1.35,cx,cy-r*2.05)
c.close_path()
lg=cairo.LinearGradient(cx-r,cy-r*2,cx+r,cy+r)
lg.add_color_stop_rgb(0,0.98,0.84,0.55); lg.add_color_stop_rgb(1,0.74,0.44,0.36)
c.set_source(lg); c.fill_preserve()
c.set_source_rgba(1,1,1,0.35); c.set_line_width(6); c.stroke()
# highlight
c.save(); c.translate(cx-r*0.42,cy-r*0.25); c.scale(0.45,1)
c.arc(0,0,r*0.42,0,2*math.pi); c.restore()
c.set_source_rgba(1,1,1,0.28); c.fill()
s.write_to_png(sys.argv[1])
