// Shapes are signed distance fields. map() returns distance and material id.
#define PI 3.14159265
float smin(float a,float b,float k){float h=max(k-abs(a-b),0.)/k;return min(a,b)-h*h*k*.25;}
float smax(float a,float b,float k){return -smin(-a,-b,k);}
float ell(vec3 p,vec3 r){float a=length(p/r),b=length(p/(r*r));return a*(a-1.)/b;}
float cap(vec3 p,vec3 a,vec3 b,float r){vec3 q=p-a,d=b-a;return length(q-d*clamp(dot(q,d)/dot(d,d),0.,1.))-r;}
float cone(vec3 p,vec3 a,vec3 b,float r1,float r2){vec3 q=p-a,d=b-a;float h=clamp(dot(q,d)/dot(d,d),0.,1.);return length(q-d*h)-mix(r1,r2,h);}
float tor(vec3 p,float R,float r){return length(vec2(length(p.xz)-R,p.y))-r;}
float box(vec3 p,vec3 b,float r){vec3 q=abs(p)-b+r;return length(max(q,0.))+min(max(q.x,max(q.y,q.z)),0.)-r;}
mat2 rot(float a){float c=cos(a),s=sin(a);return mat2(c,-s,s,c);}
vec3 sx(vec3 p){return vec3(abs(p.x),p.yz);}
void put(inout vec2 r,float d,float m){if(d<r.x)r=vec2(d,m);}
// materials: 1 skin 2 hair 3 cloth 4 cloth2 5 white 6 ink 7 gold 8 accent 9 lens 10 accent2 11 grey
#ifdef HAIR
float head(vec3 p){
  float d=ell(p-vec3(0,.25,0),vec3(.60,.61,.58));
  d=smin(d,ell(p-vec3(0,-.03,.05),vec3(.52,.43,.50)),.22);
  d=smin(d,ell(sx(p)-vec3(.27,-.08,.33),vec3(.21,.18,.2)),.16);
  vec3 e=sx(p)-vec3(.60,.10,-.03); e.xz*=rot(.35);
  float ear=ell(e,vec3(.075,.155,.115)); ear=smax(ear,-ell(e-vec3(.045,.0,.045),vec3(.04,.095,.06)),.05);
  d=smin(d,ear,.05);
  d=smin(d,ell(p-vec3(0,.045,.565),vec3(.066,.056,.07)),.06);
  return smin(d,cone(p,vec3(0,-.35,-.06),vec3(0,-.80,-.1),.17,.22),.10);
}
float scalp(vec3 p,float grow){
  float d=ell(p-vec3(0,.30,-.05),vec3(.635,.615,.62)+grow);
  return smax(d,-ell(p-vec3(0,-.06,.62),vec3(.56,.60,.62)),.07);
}
float hair(vec3 p){
#if HAIR==99 // none
  return 1e3;
#elif HAIR==0 // messy textured fringe
  float d=scalp(p,.0); d=smax(d,-(p.y+.02),.08);
  for(int i=0;i<7;i++){float f=float(i)/6.*2.-1.;
    d=smin(d,cone(p,vec3(f*.34-.05,.86,-.02),vec3(f*.52+.09,.46+.12*abs(f)+.05*sin(f*9.),.50-.12*abs(f)),.18,.035),.07);
    d=smin(d,cone(p,vec3(f*.36,.76,-.2),vec3(f*.62,1.04-.16*abs(f)+.05*cos(f*11.),-.02+.1*sin(f*7.)),.2,.03),.09);}
  return d;
#elif HAIR==1 // curls
  float d=scalp(p,-.01); d=smax(d,-(p.y-.08),.08);
  for(int i=0;i<54;i++){float k=(float(i)+.5)/54.,y=1.-k*1.18,a=float(i)*2.39996,q=sqrt(max(1.-y*y,0.));
    vec3 c=vec3(q*cos(a),y,q*sin(a)); if(c.z>.25&&c.y<.42)continue;
    d=smin(d,length(p-vec3(0,.36,-.06)-c*vec3(.60,.56,.57))-.155-.02*sin(a*3.),.035);}
  return d;
#elif HAIR==2 // bob with fringe
  float d=ell(p-vec3(0,.31,-.05),vec3(.665,.645,.64));
  d=smin(d,ell(sx(p)-vec3(.49,-.10,-.04),vec3(.20,.50,.36)),.12);
  d=smin(d,ell(p-vec3(0,-.10,-.26),vec3(.60,.52,.36)),.12);
  d=smax(d,-ell(p-vec3(0,-.09,.62),vec3(.44,.52,.62)),.06);
  for(int i=0;i<6;i++){float f=float(i)/5.*2.-1.;d=smin(d,cone(p,vec3(f*.24,.80-.05*f*f,.20),vec3(f*.40,.42+.03*f*f,.535-.13*f*f),.15,.055),.045);}
  return d+.006*sin(atan(p.x,p.z)*30.+p.y*3.);
#elif HAIR==3||HAIR==7 // hair tucked under cloth
  return scalp(p,-.03);
#elif HAIR==4 // centre part and bun
  float d=scalp(p,.0); float part=length(vec2(p.x*1.6,(p.y-.93)*.6))-.035;
  d=smax(d,-(length(vec2(p.x,0))-.012-.0*part),.05);
  d=smin(d,ell(sx(p)-vec3(.40,.50,.28),vec3(.24,.28,.26)),.12);
  return smin(d,ell(p-vec3(0,1.02,-.10),vec3(.27,.24,.26)),.05)+.006*sin(p.x*46.)*smoothstep(.2,.5,p.y);
#elif HAIR==5 // under a cap: sides and a tuft
  float d=scalp(p,-.005); d=smax(d,-(p.y-.02),.06);
  for(int i=0;i<4;i++){float f=float(i)/3.*2.-1.;d=smin(d,cone(p,vec3(f*.22,.62,.38),vec3(f*.34+.07,.40,.56-.08*f*f),.11,.03),.05);}
  return d;
#elif HAIR==6 // space buns
  float d=scalp(p,.0);
  vec3 q=sx(p)-vec3(.47,.90,-.06); d=smin(d,length(q)-.235+.014*sin(atan(q.y,q.x)*3.+length(q.xy)*34.),.04);
  for(int i=0;i<5;i++){float f=float(i)/4.*2.-1.;d=smin(d,cone(p,vec3(f*.16,.84,.2),vec3(f*.36,.47+.05*f*f,.54-.14*f*f),.14,.05),.045);}
  d=smin(d,cone(sx(p),vec3(.52,.42,.26),vec3(.56,-.16,.22),.085,.025),.05);
  return d;
#elif HAIR==8 // long waves
  vec3 w=p; w.x+=.045*sin(p.y*8.+1.)*smoothstep(.3,-.2,p.y);
  float d=ell(w-vec3(0,.32,-.06),vec3(.675,.645,.65));
  d=smin(d,cone(sx(w),vec3(.54,.28,-.04),vec3(.60,-.78,.10),.20,.17),.14);
  d=smin(d,ell(w-vec3(0,-.3,-.34),vec3(.66,.80,.32)),.12);
  d=smax(d,-ell(p-vec3(.05,-.07,.62),vec3(.47,.60,.62)),.07);
  d=smin(d,cone(p,vec3(-.10,.80,.16),vec3(.46,.44,.40),.16,.07),.10);
  d=smin(d,cone(p,vec3(-.12,.80,.14),vec3(-.50,.42,.36),.14,.06),.10);
  return d+.008*sin(atan(w.x,w.z)*26.);
#elif HAIR==9 // undercut with volume
  float d=scalp(p,-.025); d=smax(d,-(p.y-.02),.05);
  for(int i=0;i<6;i++){float f=float(i)/5.*2.-1.;
    d=smin(d,cone(p,vec3(f*.36+.05,.72,.30),vec3(f*.30-.16,1.07-.10*f*f,.16),.17,.10),.055);
    d=smin(d,cone(p,vec3(f*.34,.80,.02),vec3(f*.26-.12,1.02-.08*f*f,-.30),.2,.10),.07);}
  return d;
#elif HAIR==10 // side part, silver
  float d=scalp(p,.0); d=smax(d,-(p.y+.05),.07);
  for(int i=0;i<5;i++){float f=float(i)/4.;d=smin(d,cone(p,vec3(-.36,.70+.05*f,.36-.24*f),vec3(.50,.62+.10*sin(f*3.),.34-.30*f),.13,.09),.06);}
  return d;
#elif HAIR==13 // swept back, short at the ears
  float d=scalp(p,-.02); d=smax(d,-(p.y-.02),.05);
  for(int i=0;i<8;i++){float f=float(i)/7.*2.-1.,g=f*f; vec3 b=vec3(f*.36+.15,.90-.13*g+.05*f+.02*sin(f*9.),.14);
    d=smin(d,cone(p,vec3(f*.42-.02,.60-.07*g,.47-.20*g),b,.085,.12),.035);
    d=smin(d,cone(p,b,vec3(f*.36+.08,.76-.05*g,-.36),.115,.16),.05);}
  return d;
#elif HAIR==11 // bowl cut
  float d=ell(p-vec3(0,.31,-.04),vec3(.685,.655,.665)); d=smax(d,-(p.y-.33+.10*smoothstep(.1,-.4,p.z)*2.),.05);
  return d+.007*sin(atan(p.x,p.z)*34.);
#else // two braids
  float d=scalp(p,.0); d=smin(d,ell(sx(p)-vec3(.38,.52,.28),vec3(.26,.28,.26)),.12);
  vec3 q=sx(p);
  for(int i=0;i<6;i++){float f=float(i);d=smin(d,ell(q-vec3(.63+.012*f,.02-f*.155,.10+.035*f)-vec3(.03*(mod(f,2.)*2.-1.),0,0),vec3(.125-.007*f,.115,.115)),.03);}
  return d;
#endif
}
float torso(vec3 p){p.y-=.07;
  float d=ell(p-vec3(0,-1.42,-.08),vec3(.80,.72,.46));
  d=smin(d,ell(sx(p)-vec3(.60,-1.22,-.08),vec3(.36,.38,.36)),.28);
  return d;
}
vec2 person(vec3 p){
  vec2 r=vec2(head(p),1);
  float t=torso(p); vec3 q=sx(p);
#if TOP==0 // hoodie
  float hood=tor((p-vec3(0,-.63,-.10))*vec3(1,1,1.05),.33,.155); hood=smin(hood,ell(p-vec3(0,-.65,-.40),vec3(.44,.28,.22)),.12);
  hood=smax(hood,-cone(p,vec3(0,-.55,.34),vec3(0,-.91,.42),.05,.02),.09);
  put(r,smin(t,hood,.05),3.);
  put(r,cap(q,vec3(.10,-.73,.32),vec3(.13,-1.05,.45),.021),5.); put(r,cap(q,vec3(.13,-1.05,.45),vec3(.131,-1.11,.46),.032),8.);
#elif TOP==1 // tee
  put(r,smin(t,tor((p-vec3(0,-.72,-.08))*vec3(1,.8,1.05),.27,.045),.03),3.);
#elif TOP==2 // open jacket over tee
  put(r,t,5.);
  float j=torso(p)-.045; j=smax(j,-(box(p-vec3(0,-1.1,.5),vec3(.17+.12*(p.y+1.2),.8,.5),.03)),.05);
  put(r,j,3.);
  vec3 c=q-vec3(.27,-.78,.25); c.xy*=rot(-.62); c.yz*=rot(.5); put(r,box(c,vec3(.15,.20,.035),.035),3.);
  put(r,tor((p-vec3(0,-.74,-.08))*vec3(1,.8,1.05),.27,.035),5.);
#elif TOP==4 // suit: peaked lapels over a shirt with an open collar
  put(r,t,5.); put(r,length(p-vec3(0,-1.13,.395))-.020,11.);
  float v=.085+.42*max(p.y+1.27,0.),o=torso(p),in_=(v-q.x)*.9;
  put(r,smax(o-.045,max(in_,-p.z),.025),3.);
  float wide=p.y>-.945?.085:.245*smoothstep(-1.42,-.95,p.y);
  put(r,smax(smax(o-.085,max(in_,-p.z),.02),max((q.x-v-wide)*.9,p.y+.74),.02),3.);
  put(r,tor((p-vec3(0,-.72,-.08))*vec3(1,.55,1.05),.245,.05),5.);
  vec3 k=q-vec3(.150,-.775,.245); k.xy*=rot(-.52); k.yz*=rot(.42); k.xz*=rot(.25); put(r,box(k,vec3(.085+.12*k.y,.135,.022),.02),5.);
#elif TOP==98 // only what hides
  put(r,t,12.);
#elif TOP==3 // kurta
  float c=max(abs(length(p.xz-vec2(0,-.08))-.265)-.028,abs(p.y+.69)-.085)-.012; c=smax(c,-box(p-vec3(0,-.67,.25),vec3(.035,.2,.2),.02),.02);
  put(r,smin(t,c,.05),3.);
  put(r,box(p-vec3(0,-1.02,.34),vec3(.062,.26,.09),.03),4.);
  for(int i=0;i<3;i++)put(r,length(p-vec3(0,-.86-.12*float(i),.435+.008*float(i)))-.021,7.);
#endif
  put(r,hair(p),2.);
#if HAIR==3 // pagri
  {vec3 w=p-vec3(0,.0,0); float d=ell(w-vec3(0,.60,-.05),vec3(.735,.47,.70));
   float v=w.y*1.05-abs(w.x)*.62; d+=.020*sin(v*27.); d=smax(d,-(w.y-.36+.25*w.z*w.z-.10*abs(w.x)*2.*step(0.,w.z)*.6),.05);
   d=smax(d,-(ell(w-vec3(0,.0,.72),vec3(.50,.50,.5))),.05);
   put(r,d,4.); put(r,ell(w-vec3(0,.50,.50),vec3(.20,.13,.10)),8.);}
#endif
#if HAIR==7 // beanie
  {float a=atan(p.x,p.z+.03); float d=ell(p-vec3(0,.46,-.04),vec3(.675,.60,.65)); d=smax(d,-(p.y-.44),.02)+.007*sin(a*44.);
   put(r,d,4.); float e=length(vec2(length((p-vec3(0,0,-.04)).xz*vec2(1,1.03))-.635,(p.y-.44)*.62))-.085; put(r,e+.010*sin(a*44.),4.);
   for(int i=0;i<5;i++){float f=float(i)/4.*2.-1.;float h=cone(p,vec3(f*.30,.46,.50-.1*f*f),vec3(f*.40+.06,.32+.03*sin(f*8.),.585-.17*f*f),.075,.02);put(r,h,2.);}}
#endif
#if HAIR==5 // cap
  {float d=ell(p-vec3(0,.44,-.04),vec3(.668,.60,.65)); d=smax(d,-(p.y-.50+.06*p.z),.02); d+=.006*smoothstep(.02,.0,abs(abs(p.x)-.02)); put(r,d,4.);
   vec3 b=p-vec3(0,.53,.70); b.yz*=rot(-.16); b.y+=.32*b.x*b.x; put(r,smax(ell(b,vec3(.47,.05,.42)),-(b.z+.22),.03),8.); put(r,length(p-vec3(0,1.04,-.04))-.05,8.);
   put(r,ell(p-vec3(0,.79,.51),vec3(.13,.10,.05)),5.);}
#endif
#if HAIR==4 // jasmine
  {vec3 w=p-vec3(0,.93,-.08); w.yz*=rot(-.35); float a=atan(w.z,w.x),n=14.; a=mod(a+PI/n,2.*PI/n)-PI/n; float R=length(w.xz); vec3 c=vec3(R*cos(a)-.25,w.y,R*sin(a)); put(r,length(c)-.058,5.); put(r,length(c-vec3(.045,.02,0))-.02,7.);}
#endif
#if HAIR==12
  put(r,ell(q-vec3(.70,-.93,.29),vec3(.13,.06,.09)),8.);
#endif
#ifdef PHONES
  {vec3 w=p-vec3(0,.22,-.03); float d=length(vec2(length(w.xy)-.80,w.z))-.05; d=smax(d,-(w.y+.02),.03); put(r,d,8.);
   put(r,ell(q-vec3(.70,.10,-.02),vec3(.115,.215,.205)),8.); put(r,ell(q-vec3(.795,.10,-.02),vec3(.05,.13,.125)),10.);}
#endif
#ifdef GLASSES
  {vec3 g=q-vec3(.225,.145,.635); g.xz*=rot(.24); put(r,length(vec2(length(g.xy)-.172,g.z))-.020,6.);
   put(r,cap(q,vec3(0,.165,.685),vec3(.06,.165,.68),.017),6.); put(r,cap(q,vec3(.385,.17,.60),vec3(.63,.15,.02),.017),6.);}
#endif
#ifdef SHADES
  {vec3 g=q-vec3(.215,.150,.605); g.xz*=rot(.26); g.y+=g.x*.10; 
#if SHADES==2 // big ones
   put(r,box(g+vec3(.0,.01,-.012),vec3(.190,.140,.035),.07),9.); put(r,box(g+vec3(.0,.01,0),vec3(.228,.176,.03),.09),6.);
#else
   put(r,box(g,vec3(.205,.135,.04),.085),9.);
#endif
    put(r,cap(q,vec3(0,.19,.665),vec3(.07,.19,.655),.024),6.); put(r,cap(q,vec3(.37,.18,.58),vec3(.63,.15,.02),.022),6.);}
#endif
#if defined(BEARD)&&BEARD==2 // trimmed: along the jaw up to the ears, joined with the moustache
  {float x=abs(p.x),line=-.27+.13*smoothstep(.30,.46,x)+.42*smoothstep(.44,.60,x);
   float g=(p.y-line)*.8; vec2 m=vec2(x,p.y+.205); g=smin(g,(length(m/vec2(.275,.150))-1.)*.15,.05);
   g=smax(g,-(length(m/vec2(.195,.088))-1.)*.09,.02); g=max(g,-(p.y+.50)); g=max(g,-(p.z-.0)); g=smax(g,x-.555,.03);
   put(r,smax(head(p)-.026,g,.022),2.);}
#elif defined(BEARD)
  {float d=ell(p-vec3(0,-.09,.045),vec3(.545,.47,.535)); d=smax(d,(p.y-.02-.55*abs(p.x)*abs(p.x)*1.6),.07); d=smax(d,-ell(p-vec3(0,-.165,.62),vec3(.155,.085,.3)),.05); d=smax(d,-(p.z+.05),.08);
   put(r,d+.004*sin(p.x*60.)*sin(p.y*50.),2.);}
#endif
#ifdef TACHE
  {float d=cone(q,vec3(.02,-.075,.585),vec3(.20,-.105,.535),.052,.042); d=smin(d,cone(q,vec3(.20,-.105,.535),vec3(.31,-.02,.47),.040,.012),.03); put(r,d,2.);}
#endif
#ifdef BINDI
  put(r,ell(p-vec3(0,.335,.565),vec3(.028,.03,.018)),10.);
#endif
#ifdef JHUMKA
  {vec3 w=q-vec3(.665,-.06,.03); put(r,length(w)-.026,7.); vec3 c=w+vec3(0,.10,0); float d=smax(ell(c,vec3(.068,.075,.068)),-(c.y+.025),.015); put(r,d,7.); put(r,length(w+vec3(0,.145,0))-.02,5.);}
#endif
#ifdef HOOPS
  {vec3 w=q-vec3(.655,-.12,.03); put(r,length(vec2(length(w.yz)-.085,w.x))-.013,7.);}
#endif
  return r;
}
#endif
#ifdef SHAPE
// Eight soft bodies. All keep a calm, rounded front at the same place, so one
// set of eyes and mouths fits every one of them.
float body(vec3 p){
  float d; vec3 q=sx(p);
#if SHAPE==0 // puff
  d=ell(p-vec3(0,-.06,0),vec3(.74,.70,.60)); d=smin(d,ell(p-vec3(0,-.42,0),vec3(.82,.46,.60)),.35);
#elif SHAPE==1 // cloud
  d=ell(p-vec3(0,-.16,.02),vec3(.72,.56,.58)); d=smin(d,length(p-vec3(-.22,.34,-.04))-.44,.10); d=smin(d,length(p-vec3(.30,.22,-.06))-.40,.10);
  d=smin(d,length(p-vec3(-.60,-.20,-.04))-.36,.12); d=smin(d,length(p-vec3(.64,-.24,-.04))-.34,.12); d=smin(d,ell(p-vec3(0,-.52,0),vec3(.70,.30,.50)),.14);
#elif SHAPE==2 // flower
  d=ell(p-vec3(0,-.06,.05),vec3(.58,.58,.55)); for(int i=0;i<7;i++){float a=float(i)*2.*PI/7.+PI*.5; d=smin(d,ell(p-vec3(.52*cos(a),.52*sin(a)-.06,-.04),vec3(.33,.33,.36)),.075);}
#elif SHAPE==3 // flame
  vec3 w=p; w.x-=.16*smoothstep(.1,1.1,p.y)*sin(p.y*3.2); d=ell(w-vec3(0,-.24,0),vec3(.74,.58,.60)); d=smin(d,cone(w,vec3(0,.10,0),vec3(.10,.98,-.05),.50,.05),.20);
  d=smin(d,cone(w,vec3(.44,-.05,-.05),vec3(.66,.52,-.08),.30,.04),.14); d=smin(d,cone(w,vec3(-.44,-.08,-.05),vec3(-.62,.36,-.08),.30,.05),.14);
#elif SHAPE==4 // star
  d=ell(p-vec3(0,-.08,.04),vec3(.56,.56,.56)); for(int i=0;i<5;i++){float a=float(i)*2.*PI/5.+PI*.5; vec3 e=vec3(cos(a),sin(a),0); d=smin(d,cone(p-vec3(0,-.08,0),e*.2,e*.76,.42,.17),.16);}
#elif SHAPE==5 // ghost
  d=ell(p-vec3(0,.08,0),vec3(.68,.70,.58)); d=smin(d,cone(p,vec3(0,0,0),vec3(0,-.45,0),.60,.62),.2); d=smax(d,-(p.y+.72),.08);
  for(int i=0;i<4;i++){float x=-.48+.32*float(i); d=smin(d,length(p-vec3(x,-.72,.10-.5*x*x))-.185,.07);}
#elif SHAPE==6 // cub
  d=ell(p-vec3(0,-.08,0),vec3(.76,.68,.60)); d=smin(d,length(q-vec3(.50,.50,-.08))-.235,.10); d=smax(d,-(length(q-vec3(.52,.52,.13))-.115),.06); d=smin(d,ell(p-vec3(0,-.44,0),vec3(.70,.40,.56)),.2);
#elif SHAPE==8 // elephant
  d=ell(p-vec3(0,.02,0),vec3(.65,.60,.56)); d=smin(d,ell(p-vec3(0,-.48,-.04),vec3(.52,.36,.46)),.22);
  vec3 e=q-vec3(.73,.14,-.14); e.xz*=rot(.30); e.xy*=rot(-.12); d=smin(d,ell(e,vec3(.42,.50,.115)),.06);
  // Trunk: short, down from the face, then a happy curl up.
  d=smin(d,cone(p,vec3(0,-.04,.40),vec3(0,-.25,.63),.19,.135),.11); d=smin(d,cone(p,vec3(0,-.25,.63),vec3(.06,-.42,.70),.135,.108),.05);
  d=smin(d,cone(p,vec3(.06,-.42,.70),vec3(.21,-.47,.76),.108,.095),.05); d=smin(d,cone(p,vec3(.21,-.47,.76),vec3(.32,-.37,.80),.095,.085),.04); d+=.003*sin(length(p-vec3(.1,.1,.4))*58.)*smoothstep(.52,.62,p.z)*smoothstep(-.14,-.30,p.y);
  d=smin(d,cone(p,vec3(-.02,.56,.02),vec3(.07,.76,.05),.075,.05),.06); d=smin(d,cone(p,vec3(.07,.76,.05),vec3(.20,.78,.07),.05,.03),.03);
#else // pillow
  d=box(p-vec3(0,-.08,0),vec3(.70,.66,.52),.34)-.02*0.; d=smin(d,ell(p-vec3(0,-.08,.10),vec3(.60,.56,.50)),.2);
#endif
#if SHAPE==8
  d=smin(d,ell(q-vec3(.42,-.62,.36),vec3(.17,.13,.15)),.04);
#else
  d=smin(d,ell(q-vec3(.60,-.46,.36),vec3(.165,.125,.15)),.035); // hands
#endif
  return d;
}
vec2 person(vec3 p){
  vec2 r=vec2(body(p),3.);
#if SHAPE==8
  vec3 e=sx(p)-vec3(.73,.14,-.085); e.xz*=rot(.30); e.xy*=rot(-.12); put(r,ell(e,vec3(.30,.37,.085)),4.);
#endif
  return r;
}
#endif
#ifdef TOPPER
// Things to wear, modelled on a plain dome. The dome only hides what is behind it.
float dome(vec3 p){return ell(p-vec3(0,-.55,0),vec3(.70,.66,.58));}
vec2 person(vec3 p){
  vec2 r=vec2(1e3,0); vec3 q=sx(p);
#if TOPPER==1 // sprout
  put(r,cone(p,vec3(0,-.02,.02),vec3(.01,.30,.02),.055,.045),4.);
  for(int i=0;i<2;i++){float s=i==0?-1.:1.,z=i==0?.92:1.08; vec3 w=p-vec3(.01,.27,.02); w.xy*=rot(s*.50); w/=z; w.x-=s*.29; w.y-=.12*(1.-pow(abs(w.x)/.31,2.)); w.z-=.10*w.x*s; put(r,max(ell(w,vec3(.31,.165,.085)),-(length(vec2(w.y,w.z-.10))-.022))*z*.9,i==0?3.:8.);}
#elif TOPPER==2 // messy
  float d=ell(p-vec3(0,-.16,-.06),vec3(.66,.34,.52));
  for(int i=0;i<7;i++){float f=float(i)/6.*2.-1.; d=smin(d,cone(p,vec3(f*.36,-.02,.10),vec3(f*.62+.10,-.24+.10*abs(f)*0.-.05*cos(f*8.),.50-.18*f*f),.19,.03),.07); d=smin(d,cone(p,vec3(f*.36,.04,-.1),vec3(f*.70+.06,.40-.26*f*f+.07*cos(f*11.),.02),.21,.025),.09);}
  put(r,d,2.);
#elif TOPPER==3 // curls
  float d=ell(p-vec3(0,-.14,-.06),vec3(.62,.30,.48));
  for(int i=0;i<30;i++){float k=(float(i)+.5)/30.,y=1.-k*.95,a=float(i)*2.39996,z=sqrt(max(1.-y*y,0.)); d=smin(d,length(p-vec3(.62*z*cos(a),-.16+.40*y,-.02+.46*z*sin(a)))-.185-.02*sin(a*3.),.03);}
  put(r,d,2.);
#elif TOPPER==4 // quiff
  float d=ell(p-vec3(0,-.14,-.10),vec3(.60,.28,.46));
  for(int i=0;i<6;i++){float f=float(i)/5.*2.-1.; d=smin(d,cone(p,vec3(f*.42+.06,-.06,.30-.1*f*f),vec3(f*.36-.22,.42-.10*f*f,.16),.19,.10),.05); d=smin(d,cone(p,vec3(f*.40,.06,.0),vec3(f*.30-.16,.34-.08*f*f,-.26),.2,.1),.07);}
  put(r,d,2.);
#elif TOPPER==5 // cap
  float d=ell(p-vec3(0,-.16,-.04),vec3(.70,.55,.60)); d=smax(d,-(p.y+.14+.05*p.z),.03); d+=.007*smoothstep(.02,.0,abs(abs(p.x)-.02)); put(r,d,4.);
  vec3 b=p-vec3(0,-.10,.66); b.yz*=rot(-.20); b.y+=.30*b.x*b.x; put(r,smax(ell(b,vec3(.52,.055,.42)),-(b.z+.24),.03),8.); put(r,length(p-vec3(0,.40,-.04))-.055,8.);
  vec3 e=p-vec3(0,.14,.46); put(r,ell(e,vec3(.15,.12,.07)),5.);
#elif TOPPER==6 // beanie
  float a=atan(p.x,p.z+.03); float d=ell(p-vec3(0,-.14,-.04),vec3(.70,.56,.60)); d=smax(d,-(p.y+.12),.02)+.008*sin(a*40.); put(r,d,4.);
  float e=length(vec2(length((p-vec3(0,0,-.04)).xz*vec2(1,1.16))-.67,(p.y+.13)*.62))-.095; put(r,e+.012*sin(a*40.),4.);
  float o=length(p-vec3(0,.50,-.04)); vec3 n=normalize(p-vec3(0,.50,-.04)); put(r,(o-.165-.018*sin(n.x*22.)*sin(n.y*22.)*sin(n.z*22.))*.7,8.);
#elif TOPPER==7 // headphones
  vec3 w=p-vec3(0,-.52,.0); float d=length(vec2(length(w.xy*vec2(1,.98))-.80,w.z))-.060; d=smax(d,-(w.y+.02),.03); put(r,d,8.);
  put(r,ell(q-vec3(.77,-.56,.04),vec3(.13,.24,.23)),8.); put(r,ell(q-vec3(.875,-.56,.04),vec3(.055,.15,.145)),10.);
#elif TOPPER==8 // bunny ears
  for(int i=0;i<2;i++){float s=i==0?-1.:1.; vec3 w=p-vec3(s*.25,.28,-.04); w.xy*=rot(s*-.20); w.x-=s*.10*smoothstep(.0,.5,w.y)*float(i); put(r,ell(w,vec3(.155,.46,.11)),5.); put(r,ell(w-vec3(0,-.02,.07),vec3(.085,.34,.06)),8.);}
#else // halo ring
  vec3 w=p-vec3(0,.30,0); w.yz*=rot(.34); put(r,tor(w,.40,.065),7.);
#endif
  put(r,dome(p),12.);
  return r;
}
#endif
#ifdef THING
void face(inout vec2 r,vec3 p,float s){ // small oval eyes and a smile on props
  vec3 q=sx(p)/s; put(r,ell(q-vec3(.17,0,0),vec3(.062,.095,.05))*s,6.); put(r,length(q-vec3(.17,0,0)-vec3(.016,.035,.045))*s-.018*s,5.);
  vec3 m=p/s-vec3(0,-.06,0); float d=length(vec2(length(m.xy)-.105,m.z))-.022; d=max(d,m.y+.035); put(r,d*s,6.);
}
float palm(vec3 p){return box(p,vec3(.30,.28,.15),.13);}
void pawn(inout vec2 r,vec3 p,float m){ // a Ludo piece: gold collar, gold foot, a friendly head
  float d=box(vec3(length(p.xz)-.0,p.y+.80,0.),vec3(.50,.10,1.),.09); d=smin(d,cone(p,vec3(0,-.62,0),vec3(0,.10,0),.42,.21),.16);
  put(r,min(d,length(p-vec3(0,.45,0))-.47),m);
  put(r,tor(p-vec3(0,.035,0),.265,.07),7.); put(r,tor(p-vec3(0,-.665,0),.455,.05),7.);
  face(r,p-vec3(0,.44,.445),1.10);
}
#if THING==17
// The footprint of a cake, seen from above: 0 round, 1 square, 2 heart with its tip to the front.
float dot2(vec2 v){return dot(v,v);}
float foot(vec2 p){
 #if FORM==0
  return length(p)-.80;
 #elif FORM==1
  p*=rot(.42); vec2 q=abs(p)-.50; return length(max(q,0.))+min(max(q.x,q.y),0.)-.18;
 #else
  p=vec2(abs(p.x),.80-p.y)/1.46; float d=p.y+p.x>1.?sqrt(dot2(p-vec2(.25,.75)))-.35355:sqrt(min(dot2(p-vec2(0,1)),dot2(p-.5*max(p.x+p.y,0.))))*sign(p.x-p.y); return d*1.46-.06;
 #endif
}
float slab(float f,float y,float h,float r){vec2 w=vec2(f+r,abs(y)-h+r);return min(max(w.x,w.y),0.)+length(max(w,0.))-r;}
#endif
vec2 thing(vec3 p){
  vec2 r=vec2(1e3,0);
#if THING==1 // pencil with a scribble
  vec3 w=p-vec3(.10,.12,0); w.xy*=rot(-.56); w.xz*=rot(.35);
  float a=atan(w.x,w.z),R=length(w.xz),h=.30; float hexr=R*cos(mod(a+PI/6.,PI/3.)-PI/6.);
  float body=max(hexr-.245,abs(w.y-.02)-.52)-.03; put(r,body,3.);
  put(r,max(R-.315,abs(w.y-.60)-.055)-.025,11.); put(r,ell(w-vec3(0,.74,0),vec3(.30,.21,.30)),8.);
  float tip=(R-.30*(clamp((w.y+1.0)/.48,0.,1.)))*.85; tip=max(tip,max(w.y+.50,-(w.y+1.0))); put(r,tip-.01,4.);
  float lead=(R-.30*(clamp((w.y+1.0)/.48,0.,1.))-.012)*.85; lead=max(lead,max(w.y+.84,-(w.y+1.0)))-.012; put(r,lead,6.);
  vec3 f=w; f.xz*=rot(-.35+.0); face(r,f-vec3(0,.10,.275),.80);
  vec3 s=p-vec3(-.62,-.86,.0); float sc=1e3; float x=clamp(s.x,-.34,.34); sc=length(vec3(s.x-x,s.y-.10*sin(x*15.),s.z))-.05; put(r,sc*.6,10.);
#elif THING==2 // bingo balls
  vec3 a=p-vec3(-.10,-.08,.12); vec3 n=normalize(a); float A=acos(clamp(dot(n,normalize(vec3(.06,.10,1))),-1.,1.)); put(r,length(a)-.74,A<.62?5.:3.);
  vec3 z=a-vec3(.05,.07,.735); float seven=min(cap(z,vec3(-.13,.19,-.03),vec3(.15,.19,-.03),.052),cap(z,vec3(.15,.19,-.03),vec3(-.04,-.20,-.02),.052)); put(r,seven,6.);
  vec3 b=p-vec3(.60,.60,-.35); put(r,length(b)-.40,8.);
  vec3 c=p-vec3(-.72,.66,-.45); put(r,length(c)-.30,4.);
#elif THING==3 // X and O
  vec3 a=p-vec3(-.30,-.22,.10); a.xz*=rot(.32); vec3 u=a; u.xy*=rot(PI/4.); float x=min(box(u,vec3(.62,.185,.17),.15),box(u,vec3(.185,.62,.17),.15)); x=smin(box(u,vec3(.62,.185,.17),.15),box(u,vec3(.185,.62,.17),.15),.06); put(r,x,3.);
  face(r,a-vec3(0,.02,.175),.80);
  vec3 b=p-vec3(.50,.44,-.22); b.xz*=rot(-.38); put(r,length(vec2(length(b.xy)-.33,b.z))-.165,8.);
#elif THING==9
  vec3 a=p; a.xz*=rot(.24); a.yz*=rot(-.10); vec3 u=a; u.xy*=rot(PI/4.); put(r,smin(box(u,vec3(.86,.25,.22),.20),box(u,vec3(.25,.86,.22),.20),.08),3.); face(r,a-vec3(0,.03,.235),1.05);
#elif THING==10
  vec3 a=p; a.xz*=rot(-.24); a.yz*=rot(-.10); put(r,length(vec2(length(a.xy)-.54,a.z))-.245,3.); face(r,a-vec3(0,.56,.235),.80);
#elif THING==4 // question block
  vec3 a=p; a.xz*=rot(-.36); a.yz*=rot(-.20); a.xy*=rot(-.08); put(r,box(a,vec3(.62,.62,.62),.20),3.);
  vec3 f=a-vec3(0,.10,.63); float d=length(vec2(length(f.xy-vec2(0,.09))-.175,f.z))-.066; float an=atan(f.x,f.y-.09); d=max(d,-(length(vec2(f.x+.12,f.y+.06))-.155)); 
  d=min(d,cap(f,vec3(.01,-.085,0),vec3(0,-.19,0),.066)); d=min(d,length(f-vec3(0,-.375,0))-.082); put(r,d,5.);
#elif THING==5||THING==6||THING==7 // hands
  vec3 w=p; w.xz*=rot(-.38); w.xy*=rot(THING==5?.10:-.06); w.y+=.12;
  put(r,cone(w,vec3(0,-3.4,0),vec3(0,-.72,0),.40,.33),3.); float cuff=max(length(w.xz)-.285-.006*sin(atan(w.z,w.x)*30.),abs(w.y+.70)-.05)-.075; put(r,cuff,8.);
  float d=smin(palm(w-vec3(0,-.10,0)),cone(w,vec3(0,-.65,0),vec3(0,-.2,0),.21,.2),.16);
 #if THING==5
  d=smin(d,box(w-vec3(0,.06,.03),vec3(.36,.32,.25),.2),.1);
  for(int i=0;i<4;i++){float x=-.27+.18*float(i);float g=cap(w,vec3(x,.27,.18),vec3(x,.01,.31),.102);d=smin(d,g,.030);}
  d=smin(d,cone(w,vec3(-.34,-.18,.14),vec3(.05,-.07,.41),.125,.105),.035);
  float nail=ell(w-vec3(.045,-.035,.490),vec3(.075,.058,.040));
 #elif THING==6
  d=smin(d,box(w-vec3(0,-.02,0),vec3(.35,.33,.14),.13),.1);
  for(int i=0;i<4;i++){float x=-.27+.18*float(i);float l=i==0?.60:i==3?.62:i==1?.76:.79;float g=cone(w,vec3(x,.18,0),vec3(x*1.22,l,.02),.102,.090);d=smin(d,g,.035);}
  d=smin(d,cone(w,vec3(-.24,-.22,.05),vec3(-.62,.16,.10),.13,.098),.08);
  float nail=9.;
 #else
  d=smin(d,box(w-vec3(0,-.02,0),vec3(.34,.32,.17),.15),.1);
  d=smin(d,cone(w,vec3(-.17,.18,.02),vec3(-.36,.86,.02),.112,.095),.04); d=smin(d,cone(w,vec3(.04,.18,.02),vec3(.18,.88,.02),.112,.095),.04);
  for(int i=0;i<2;i++){float x=.12+.18*float(i);d=smin(d,cap(w,vec3(x,.18,.13),vec3(x-.02,-.04,.25),.10),.03);}
  d=smin(d,cone(w,vec3(-.32,-.20,.10),vec3(.10,-.02,.34),.12,.10),.035);
  float nail=ell(w-vec3(.095,.012,.418),vec3(.072,.055,.040));
 #endif
  put(r,d,1.); put(r,nail,10.);
#elif THING==11||THING==14 // Ludo piece seen from above: white foot, gold ring, enamel top. 14 has a flat top for a number
  vec3 w=p-vec3(0,THING==11?-.16:-.02,0); w.yz*=rot(-.86); float R=length(w.xz);
  put(r,box(vec3(R,w.y+.10,0.),vec3(.82,.15,1.),.12),5.); put(r,tor(w-vec3(0,.055,0),.655,.050),7.);
 #if THING==11
  float d=ell(w-vec3(0,.06,0),vec3(.60,.26,.60)); d=smin(d,cone(w,vec3(0,.10,0),vec3(0,.50,0),.36,.20),.22); d=smin(d,length(w-vec3(0,.66,0))-.36,.05); put(r,d,3.);
 #else
  put(r,box(vec3(R,w.y-.10,0.),vec3(.60,.13,1.),.12),3.);
 #endif
#elif THING==12 // gold star
  vec3 w=p; w.xz*=rot(.22); w.yz*=rot(-.16); w.z*=1.7; float d=ell(w,vec3(.44,.44,.44));
  for(int i=0;i<5;i++){float a=float(i)*2.*PI/5.+PI*.5; d=smin(d,cone(w,vec3(0),vec3(cos(a),sin(a),0)*.70,.42,.19),.10);} put(r,d*.58,7.);
#elif THING==15 // a cassette whose reels are eyes, and a note behind it
  vec3 a=p-vec3(-.04,-.10,.10); a.xz*=rot(-.30); a.yz*=rot(-.16); a.xy*=rot(.07);
  put(r,box(a,vec3(.86,.58,.20),.13),3.); put(r,box(a-vec3(0,.05,.20),vec3(.68,.31,.02),.02),5.);
  vec3 q=sx(a)-vec3(.33,.06,.235); put(r,max(length(q.xy)-.205,abs(q.z)-.02)-.012,6.); put(r,max(length(q.xy)-.115,abs(q.z)-.035)-.012,5.);
  for(int i=0;i<3;i++){vec3 t=q; t.xy*=rot(float(i)*2.094+.4); put(r,box(t-vec3(0,.135,.012),vec3(.022,.05,.025),.01),5.);} put(r,length(q-vec3(0,0,.03))-.050,6.);
  vec3 m=a-vec3(0,-.075,.235); float d=length(vec2(length(m.xy)-.10,m.z))-.022; put(r,max(d,m.y+.03),6.);
  put(r,box(a-vec3(0,-.44,.20),vec3(.42,.085,.035),.03),8.);
  vec3 n=p-vec3(.70,.52,-.30); n.xy*=rot(-.16); put(r,ell(n-vec3(-.12,-.26,0),vec3(.17,.13,.12)),8.); put(r,cap(n,vec3(.02,-.24,0),vec3(.02,.32,0),.048),8.); put(r,cone(n,vec3(.02,.32,0),vec3(.24,.12,0),.07,.035),8.);
#elif THING==13 // a die with a face, and two pieces behind it
  vec3 a=p-vec3(-.20,-.34,.25); a.xz*=rot(-.50); a.yz*=rot(-.34); a.xy*=rot(-.06); put(r,box(a,vec3(.52),.16),5.);
  face(r,a-vec3(0,.03,.50),1.15);
  for(int i=0;i<2;i++)for(int j=0;j<2;j++){vec2 k=vec2(float(i),float(j))*.46-.23; put(r,ell(a-vec3(k.x,.52,k.y),vec3(.085,.022,.085)),10.); put(r,ell(a-vec3(.52,k.x,k.y),vec3(.022,.085,.085)),6.);}
  put(r,ell(a-vec3(0,.52,0),vec3(.085,.022,.085)),10.);
  vec3 u=p-vec3(.56,.20,-.35); u.xy*=rot(.16); u.yz*=rot(-.22); vec2 q=vec2(1e3,0); pawn(q,u/.88,3.); q.x*=.88; if(q.x<r.x)r=q;
  vec3 v=p-vec3(-.52,.46,-.70); v.xy*=rot(-.18); v.yz*=rot(-.22); q=vec2(1e3,0); pawn(q,v/.66,8.); q.x*=.66; if(q.x<r.x)r=q;
#elif THING==16 // 2048: a tile, a glossy cushion with a raised plate
  vec3 w=p; w.yz*=rot(-.20); put(r,box(w,vec3(.94,.92,.36),.34),3.); put(r,box(w-vec3(0,.02,.27),vec3(.75,.73,.12),.119),8.);
#elif THING==17 // a cake in parts, all seen from the same place, so they stack as pictures: PART 0 tray, 1 sponge, 2 cream, 3 icing
  vec3 w=p; w.yz*=rot(-.62); float f=foot(w.xz),a=atan(w.x,w.z);
 #if PART==0
  put(r,slab(f-.09-.018*sin(a*(FORM==0?36.:28.)),w.y,.035,.03)*.8,3.); put(r,slab(f-.03,w.y-.03,.03,.02),8.);
 #elif PART==1
  float crumb=sin(w.x*31.+sin(w.z*17.)*2.)*sin(w.y*37.+w.x*9.)*sin(w.z*29.+w.y*13.); put(r,(slab(f,w.y,.17,.05)+.006*crumb)*.8,3.);
 #elif PART==2
  float g=f-.015-.028*abs(sin(a*9.)); put(r,slab(g,w.y,.055,.05)*.75,3.);
 #else
  float n=a*7.+.6*sin(a*3.),drip=.10+.075*sin(n)+.045*sin(a*4.+1.); vec2 e=vec2(f-.035+.055,max(w.y-.05,-w.y-drip)+.055); put(r,(min(max(e.x,e.y),0.)+length(max(e,0.))-.055)*.6,3.);
  float rim=abs(f+.13)-.0; put(r,(length(vec2(rim,w.y-.06))-.062-.014*sin(a*30.))*.6,8.);
 #endif
#elif THING==18 // what goes on top of a cake: 0 cherries, 1 star, 2 blueberries, 3 candle
  vec3 w=p; w.yz*=rot(-.42);
 #if PART==0
  for(int i=0;i<3;i++){vec3 c=i==0?vec3(-.36,-.30,.16):i==1?vec3(.36,-.30,.10):vec3(.0,-.28,-.30); float d=length(w-c)-.31; d=smax(d,-(length(w-c-vec3(0,.36,0))-.10),.06); put(r,d,3.); put(r,cap(w,c+vec3(0,.24,0),mix(c+vec3(0,.5,0),vec3(.10,.72,-.05),.62),.026),8.); put(r,cap(w,mix(c+vec3(0,.5,0),vec3(.10,.72,-.05),.62),vec3(.10,.72,-.05),.026),8.);}
  vec3 l=w-vec3(.30,.70,-.05); l.xy*=rot(-.35); put(r,ell(l,vec3(.25,.05,.12)),8.);
 #elif PART==1
  vec3 q=w-vec3(0,.06,0); q.yz*=rot(.30); q.z*=1.6; float d=ell(q,vec3(.42)); for(int i=0;i<5;i++){float a=float(i)*2.*PI/5.+PI*.5; d=smin(d,cone(q,vec3(0),vec3(cos(a),sin(a),0)*.66,.40,.17),.10);} put(r,d*.6,3.); face(r,w-vec3(0,.02,.30),1.0);
 #elif PART==2
  for(int i=0;i<6;i++){float k=float(i); vec3 c=i<5?vec3(.44*cos(k*1.2566+.3),-.28,.40*sin(k*1.2566+.3)):vec3(0,.02,0); vec3 n=normalize(vec3(.25*sin(k*2.),.9,.45)); vec3 b=w-c; float d=length(b)-.27; float y=dot(b,n),x=length(b-n*y); float g=atan(dot(b,cross(n,vec3(1,0,0))),b.x); d=smax(d,-(length(b-n*.29)-.085-.022*sin(g*5.)),.03); put(r,d,3.);}
 #else
  float t=w.y*9.+atan(w.x,w.z); put(r,box(vec3(length(w.xz),w.y+.12,0),vec3(.23,.46,1.),.07),sin(t)>.0?3.:5.); put(r,cap(w,vec3(0,.30,0),vec3(0,.42,0),.02),6.);
  vec3 q=w-vec3(0,.60,0); float d=smin(length(q)-.17,cone(q,vec3(0,0,0),vec3(.02,.32,0),.16,.015),.05); put(r,d,8.);
 #endif
#elif THING==19 // the machine over the belt: a kind face and a nozzle
  put(r,box(p-vec3(0,.34,0),vec3(.74,.50,.44),.26),3.); put(r,box(p-vec3(0,1.6,-.05),vec3(.20,1.,.18),.08),11.);
  put(r,box(vec3(length(p.xz),p.y+.22,0),vec3(.42,.07,1.),.05),7.);
  put(r,cone(p,vec3(0,-.22,0),vec3(0,-.62,0),.34,.13),5.); put(r,tor(p-vec3(0,-.70,0),.12,.055),8.);
  face(r,p-vec3(0,.34,.435),1.25); vec3 q=sx(p)-vec3(.78,.36,0); put(r,ell(q,vec3(.10,.17,.17)),8.);
#elif THING==20 // the box a good cake leaves in
  vec3 w=p-vec3(0,-.10,0); w.yz*=rot(-.36); w.xz*=rot(.42); put(r,box(w-vec3(0,-.08,0),vec3(.66,.50,.66),.07),3.); put(r,box(w-vec3(0,.42,0),vec3(.72,.13,.72),.06),5.);
  put(r,box(w,vec3(.13,.565,.735),.03),8.); put(r,box(w,vec3(.735,.565,.13),.03),8.);
  vec3 q=sx(w)-vec3(.22,.70,0); q.xy*=rot(-.45); put(r,smax(ell(q,vec3(.24,.15,.13)),-ell(q-vec3(.02,0,.04),vec3(.13,.07,.16)),.03),8.); put(r,ell(w-vec3(0,.64,0),vec3(.10,.09,.10)),8.);
#elif THING==21 // the cake for the front page: two layers, icing, a cherry and a face
  vec3 w=p-vec3(0,-.16,0); w.yz*=rot(-.30); float R=length(w.xz),a=atan(w.x,w.z);
  put(r,box(vec3(R,w.y+.70,0),vec3(1.0,.05,1.),.045),5.);
  float crumb=.005*sin(w.x*31.+sin(w.z*17.)*2.)*sin(w.y*37.)*sin(w.z*29.);
  put(r,box(vec3(R,w.y+.44,0),vec3(.80,.24,1.),.07)+crumb,4.); put(r,(box(vec3(R-.02*abs(sin(a*9.)),w.y+.16,0),vec3(.81,.07,1.),.065))*.8,5.); put(r,box(vec3(R,w.y-.10,0),vec3(.78,.22,1.),.07)+crumb,4.);
  float drip=.16+.10*sin(a*7.+.6*sin(a*3.))+.05*sin(a*4.+1.); vec2 e=vec2(R-.83+.08,max(w.y-.42,-(w.y-.34)-drip)+.08); put(r,(min(max(e.x,e.y),0.)+length(max(e,0.))-.08)*.6,3.);
  for(int i=0;i<8;i++){float k=float(i)*PI/4.+.39; put(r,ell(w-vec3(.60*sin(k),.46,.60*cos(k)),vec3(.15,.12,.15)),5.);}
  vec3 c=w-vec3(0,.66,0); put(r,length(c)-.26,8.); put(r,cap(c,vec3(0,.20,0),vec3(.10,.46,0),.026),6.);
  face(r,w-vec3(0,-.12,.80),1.25);
#elif THING==22 // a round maze with a runner in it and the star in the middle
  vec3 w=p-vec3(0,-.10,0); w.yz*=rot(-.80); float R=length(w.xz),a=atan(w.x,w.z);
  put(r,box(vec3(R,w.y+.16,0),vec3(1.06,.10,1.),.09),5.);
  for(int i=0;i<3;i++){float q=i==0?.98:i==1?.68:.38,g=i==0?.35:i==1?2.6:-1.2,wide=.24/q; float ring=max(abs(R-q)-.055,abs(w.y+.0)-.13)-.02; float da=abs(mod(a-g+PI,2.*PI)-PI); put(r,max(ring,(wide-da)*R)*.9,3.);}
  for(int i=0;i<3;i++){float k=i==0?-.75:i==1?1.55:3.6; vec3 b=w; b.xz*=rot(k); put(r,box(b-vec3(0,0,i==1?.53:.83),vec3(.055,.15,.13),.03),3.);}
  vec3 c=w-vec3(.42,.16,.70); put(r,length(c)-.20,8.); vec3 f=p-vec3(0,-.10,0); vec3 e=w-vec3(.42,.16,.70); e.yz*=rot(.80); face(r,e-vec3(0,.02,.185),.62);
  vec3 z=w-vec3(0,.10,0); z.yz*=rot(.62); z.z*=1.6; float d=ell(z,vec3(.17)); for(int i=0;i<5;i++){float t=float(i)*2.*PI/5.+PI*.5; d=smin(d,cone(z,vec3(0),vec3(cos(t),sin(t),0)*.27,.16,.07),.04);} put(r,d*.6,7.);
#elif THING==23 // a coiled snake with a ladder behind it
  vec3 l=p-vec3(.46,.12,-.62); l.xy*=rot(-.30); l.yz*=rot(.10);
  for(int i=0;i<2;i++){float x=i==0?-.27:.27; put(r,cap(l,vec3(x,-1.05,0),vec3(x,.98,0),.072),7.);}
  for(int i=0;i<5;i++){float y=-.72+.36*float(i); put(r,cap(l,vec3(-.27,y,0),vec3(.27,y,0),.056),7.);}
  vec3 w=p-vec3(-.12,-.46,.10); w.yz*=rot(-.20);
  float d=tor(w-vec3(0,-.20,0),.56,.215); d=smin(d,tor(w-vec3(.02,.13,0),.41,.195),.03);
  d=smin(d,cone(w,vec3(-.40,.20,.05),vec3(-.10,.52,.0),.19,.18),.10); d=smin(d,cone(w,vec3(-.10,.52,0),vec3(.0,.80,.10),.18,.20),.12);
  vec3 h=w-vec3(.02,1.00,.16); h.xy*=rot(.06); d=smin(d,ell(h,vec3(.43,.34,.37)),.10);
  float tail=cone(w,vec3(.50,-.20,.28),vec3(.92,-.10,.40),.17,.05); d=smin(d,tail,.10);
  float A=atan(w.x,w.z); float m=3.; if(w.y<.34&&sin(A*9.+w.y*3.)>.55)m=8.; put(r,d,m);
  face(r,h-vec3(0,.03,.345),1.02);
  vec3 k=h-vec3(.0,-.20,.36); put(r,cap(k,vec3(0,0,0),vec3(.0,-.09,.10),.026),10.); put(r,cap(sx(k),vec3(0,-.09,.10),vec3(.055,-.155,.13),.022),10.);
#elif THING==24 // two glasses of sorted colours, the front one with a face
  for(int i=0;i<2;i++){vec3 w=i==0?p-vec3(-.24,-.10,.18):p-vec3(.46,.10,-.42); w.xy*=rot(i==0?.10:-.20); w.yz*=rot(-.12); if(i==1)w/=.86; float R=length(w.xz);
    float body=max(w.y-.62,smax(cap(w,vec3(0,-.52,0),vec3(0,.9,0),.42),-9.,.01)); float m; float y=w.y+.012*sin(w.x*9.);
    if(i==0)m=y>.22?3.:y>-.22?8.:4.; else m=y>.05?10.:3.; float g=body-.0; vec2 q=vec2(g,m); if(i==1)q.x*=.86; if(q.x<r.x)r=q;
    float rim=tor(w-vec3(0,.64,0),.415,.062); float glass=max(abs(R-.425)-.02,abs(w.y-.66)-.16)-.012; float t=min(rim+0.,1e3); t=min(tor(w-vec3(0,.86,0),.425,.055),glass); if(i==1)t*=.86; put(r,t,5.);
    if(i==0)face(r,w-vec3(0,.06,.405),.98);}
  vec3 s=p-vec3(-.10,.62,.10); s.xy*=rot(-.34); put(r,cap(s,vec3(0,-.1,0),vec3(0,.66,0),.052),10.);
#elif THING==25 // a tower of three floors, the top one just landing
  for(int i=0;i<3;i++){
    vec3 c=i==0?vec3(.04,-.66,0):i==1?vec3(-.05,-.06,0):vec3(.10,.60,0); vec3 w=p-c; if(i==2)w.xy*=rot(.17); w.yz*=rot(-.16); w.xz*=rot(-.46);
    put(r,box(w,vec3(.56,.255,.50),.07),i==1?8.:3.); put(r,box(w-vec3(0,.265,0),vec3(.62,.052,.56),.045),5.);
    if(i==1){face(r,w-vec3(0,.02,.485),1.12);}
    else for(int k=0;k<2;k++){vec3 q=w-vec3(k==0?-.25:.25,-.02,.50); put(r,smin(box(q-vec3(0,-.03,0),vec3(.115,.10,.03),.02),max(length(q.xy-vec2(0,.06))-.115,abs(q.z)-.03),.01),5.); q.z-=.02; put(r,smin(box(q-vec3(0,-.03,0),vec3(.080,.075,.03),.02),max(length(q.xy-vec2(0,.055))-.080,abs(q.z)-.03),.01),4.);}
    for(int k=0;k<2;k++){vec3 q=w-vec3(-.56,-.02,k==0?-.20:.22); q.xz=q.zx; if(i!=1){put(r,box(q,vec3(.10,.13,.028),.03),5.); put(r,box(q,vec3(.066,.096,.045),.03),4.);}}
  }
  put(r,box(p-vec3(0,-1.0,0),vec3(.86,.045,.62),.045),10.);
  for(int i=0;i<2;i++){vec3 q=p-vec3(i==0?-.62:.68,-.90,.36); put(r,length(q)-(i==0?.13:.10),10.);}
#elif THING==26 // the winner's crown: a soft gold ring with five points, pearls and jewels
  vec3 w=p-vec3(0,-.05,0); w.yz*=rot(-.30); float d=box(vec3(length(w.xz)-.68,w.y+.34,0),vec3(.115,.15,1.),.11);
  for(int i=0;i<5;i++){float a=float(i)*2.*PI/5.+PI*.5; vec3 o=vec3(cos(a),0,sin(a)); d=smin(d,cone(w,o*.66+vec3(0,-.26,0),o*.86+vec3(0,.44,0),.25,.075),.13); put(r,length(w-o*.88-vec3(0,.54,0))-.125,5.);
    float b=a+PI/5.; vec3 g=w-vec3(cos(b),0,sin(b))*.80-vec3(0,-.33,0); put(r,length(g)-.082,8.); g=w-o*.80-vec3(0,-.33,0); put(r,length(g)-.105,3.);}
  put(r,d*.8,7.);
  put(r,ell(w-vec3(0,-.22,0),vec3(.60,.34,.60)),4.);
#elif THING==8 // the logo: three friends in a hug
  vec3 a=p-vec3(0,-.46,.30); float d=ell(a,vec3(.66,.62,.52)); d=smin(d,ell(a-vec3(0,-.35,0),vec3(.74,.45,.52)),.2); put(r,d,3.);
  face(r,a-vec3(0,.07,.515),1.22);
  vec3 b=p-vec3(-.44,.40,-.28); float e=smin(ell(b,vec3(.45,.50,.42)),ell(b-vec3(-.02,-.5,0),vec3(.5,.6,.42)),.2); put(r,e,4.); vec3 bf=b; bf.xy*=rot(.16); face(r,bf-vec3(.02,.13,.41),.86);
  vec3 c=p-vec3(.46,.52,-.38); float g=smin(ell(c,vec3(.43,.48,.42)),ell(c-vec3(.02,-.6,0),vec3(.5,.7,.42)),.2); put(r,g,8.); vec3 cf=c; cf.xy*=rot(-.16); face(r,cf-vec3(-.02,.15,.41),.86);
  // little hands resting on the front friend
  put(r,ell(p-vec3(-.45,.02,.40),vec3(.15,.12,.14)),4.); put(r,ell(p-vec3(.45,.02,.40),vec3(.15,.12,.14)),8.);
#endif
  return r;
}
#endif
