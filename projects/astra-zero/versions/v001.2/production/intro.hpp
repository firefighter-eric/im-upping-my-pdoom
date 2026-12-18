// The opening is timed in quarter notes of the provisional cue.
// Cabinet coordinates remain identical when we revisit it with a diamond.
constexpr double tempo=122;
constexpr int totalFrames=1299;
bool paperBeat(double b){return (b>=8&&b<16)||(b>=32&&b<40)||(b>=64&&b<72);}
void impression(double x,double y,double w,double t,RGB color){
  for(int j=0;j<75;j++){
    double xt=x+j*w/75;
    box(xt,y,(.19+.68*rnd(j*23))*w/75,t,color,.95);}
}
void headline(double b){
  // End of the tape is a single 1 followed by forty-eight zeros.
  double exit=ease(7.3,8,b),reach=arrive(b/1.1);
  for(int j=-5;j<=5;j++){
    push(960,540,.03);
    for(int k=0;k<30;k++){
      double x=fmod(k*88.+b*(32+abs(j)*3)+j*187+5280,2640.)-1320;
      text("0",x,122*j,134,(k+j)%11==0?red:cream,mono,.5,.04+.042*(j%2==0));}
    pop();}
  glow(947,537,688,0xc93106,.34);
  push(960,530,0,.94+.045*reach+.004*b+exit*.1);
  fade(1-exit*.85);
  text("Astra 是怎么在自动售货机测评里",0,-283-38*(1-reach),91,cream,han,.5);
  text("赚到",-785,78,116,cream,han);
  text("10",-151,37,494,cream,heavy,.5,1,606);
  double step=arrive((b-.18)*1.6);
  text("48",177,-98-32*step,224,red,heavy,0,1,269);
  text("美元的？",449,80,104,cream,han,0,1,394);
  pop();
  double z=arrive((b-.5)/3.);
  for(int i=0;i<49;i++){
    double x=960+(i-24)*25;
    text(i?"0":"1",x,853,33,i?cream:red,mono,.5,i<=z*48?.92:.09);}
  line(347,898,1573,898,cream,1,.39);
  text("GPT-6.3 ASTRA    /    最佳单局的模拟年末余额超过了这个数",960,950,41,cream,han,.5,reach);}
void handover(double u){
  grid(ink,.063,64);machine(u+8,false);
  double on=arrive(.22+u*1.7);
  push(852+120*(1-on),0);fade(on);
  text("A N D O N   L A B S",0,219,30,darkred,mono);
  text("Vending-Bench 2",0,342,113,ink,heavy,0,1,912);
  text("一场 AI 模拟经营测试",0,466,65,ink,han);
  line(0,553,923,553,ink,2);
  double ask=arrive((u-1.1)*1.3);
  text("让 AI 独自经营",0,677+36*(1-ask),96,ink,han,0,ask);
  double v=arrive((u-2.15)*1.6);
  text("一台自动售货机。",0,821+35*(1-v),110,darkred,han,0,v);
  pop();}
void initial(double u){
  grid(cream,.035,96);
  double v=arrive(u*1.4),w=arrive((u-1.15)*1.5);
  glow(520,536,518,0xc2380c,.36);
  for(int i=0;i<15;i++){
    push(495,540,.21*u+.012*i);
    oval(0,0,380+i*3,288+i*6,i%6==0?red:cream,1.2,.21+i*.009);
    pop();}
  push(485,544-93*(1-v));fade(v);
  text("启动资金",0,-154,64,cream,han,.5);
  text("$500",0,44,211,red,heavy,.5,1,575);
  text("USD      /      PER MODEL",0,207,25,cream,mono,.5,.82);
  pop();
  line(960,157,960,915,cream,1,.4);cross(960,177,10,cream);cross(960,895,10,cream);
  push(1414,537);fade(w);
  // Every calendar tick represents one simulated day.
  for(int i=0;i<365;i++){
    double a=i*tau/365-M_PI_2,r=i%30?330:303;
    line(r*cos(a),r*sin(a),348*cos(a),348*sin(a),i%30?cream:red,i%30?1.8:4,i<=u*103?.91:.23);}
  text("模拟经营",0,-144,64,cream,han,.5);
  text("365",-49,42,221,cream,heavy,.5,1,431);text("天",185,87,90,red,han);
  double a=min(1.,u/3.6)*tau-M_PI_2;star(344*cos(a),344*sin(a),82);
  text("DAY 001     →     DAY 365",0,216,23,cream,mono,.5,.76);
  pop();}
void taskIcon(int n,double u){
  if(n==0){
    rect(-106,-67,212,134,cream,5);
    double open=arrive(u*1.8);
    poly({{-106,-67},{0,18-154*open},{106,-67}},red,6);
    poly({{-106,65},{-16,-7},{16,-7},{106,65}},cream,3);
    text("$",0,-51,69,red,heavy,.5,open);
  }else if(n==1){
    double y=-23-70*(1-arrive(u*1.2));
    for(int k=0;k<2;k++){
      double x=(k?1:-1)*85;
      poly({{0,y+20},{x,y-19},{x,y+77},{0,y+118},{0,y+20}},cream,4);
      poly({{x,y-19},{0,y-59},{0,y+20}},cream,2,.6);
      poly({{0,y+20},{x*1.44,y-21},{x,y-59},{0,y-20}},red,3);}
    box(-14,y-40,28,72,red);poly({{-29,y+31},{0,y+56},{29,y+31}},red,0);
  }else if(n==2){
    push(0,0,-.29+.19*exp(-u)*sin(6*u));
    poly({{-109,0},{-51,-75},{106,-75},{106,75},{-51,75},{-109,0}},cream,5);
    oval(-61,0,10,10,red,0);text("$",21,0,104,red,heavy,.5);pop();
  }else{
    push(0,0,.45*exp(-u));pen(cream,5);CGContextAddArc(c,0,0,99,-2.57,2.4,false);CGContextStrokePath(c);
    poly({{-95,-21},{-91,-71},{-39,-73}},red,0);text("$",0,0,104,cream,heavy,.5);pop();}
}
void duties(double u){
  text("每一步都由 AI 自己来。",960,206,108,cream,han,.5);
  const char* labels[]={"谈进价","补库存","定售价","办退款"};
  const char* en[]={"NEGOTIATE","RESTOCK","PRICE","REFUND"};
  box(178,545,1564,1,cream,.31);
  for(int i=0;i<4;i++){
    double time=u-1.31*i;double f=arrive(time*1.44+.11);
    push(331+420*i,542+36*(1-f));
    oval(0,0,170,170,0x0b090b,0);
    oval(0,0,170,170,cream,1.5,.4);
    for(int j=0;j<64;j++){
      double a=j*tau/64;line(150*cos(a),150*sin(a),158*cos(a),158*sin(a),j%4?cream:red,1.2,.49);}
    if(time>=0){
      pen(red,4);CGContextAddArc(c,0,0,170,-M_PI_2,-M_PI_2+tau*f,false);CGContextStrokePath(c);
      glow(0,0,162,red,.28+.36*exp(-time*3));
      fade(f);taskIcon(i,time);}
    text(labels[i],0,281,73,cream,han,.5,.28+.72*f);
    text(en[i],0,359,23,red,mono,.5,f);
    pop();}
  for(int i=0;i<3;i++){double x=542+420*i;poly({{x-9,534},{x+9,545},{x-9,556}},red,0);}}
void scoring(double u){
  grid(ink,.05,55);
  double slide=arrive(u/1.3);
  // Feed the receipt upward; a red pencil circles the bank balance.
  push(490,541+660*(1-slide),-.125+.004*u);
  vector<P> paper;
  for(int j=0;j<=44;j++)paper.push_back({-330.+15*j,-399.+13*(j%2)});
  for(int j=44;j>=0;j--)paper.push_back({-330.+15*j,399.-13*(j%2)});
  push(17,27);poly(paper,ink,0,.14);pop();poly(paper,0xfffbf3,0);paper.push_back(paper[0]);poly(paper,ink,2);
  text("VENDINGS  &  STUFF",0,-288,38,ink,mono,.5);
  text("YEAR END    /    365",0,-216,24,ink,mono,.5);
  for(int y:{-157,87,250})for(int i=0;i<45;i++)box(-268+12*i,y,8,2,ink,.71);
  for(int j=0;j<3;j++){
    text(array<const char*,3>{"INVENTORY","UNSOLD GOODS","PENDING"}[j],-257,-106+j*69,31,ink,mono);
    text("-----",251,-106+j*69,28,ink,mono,1);
    double len=arrive((u-1-.29*j)*2);line(-270,-99+j*69,-270+540*len,-115+j*69,darkred,3,len);}
  text("银行余额",0,171,85,ink,han,.5);impression(-238,295,476,44,ink);
  vector<P> circle;
  for(int j=0;j<=180*arrive((u-3.2)/1.6);j++){
    double a=j*.038-2.13;circle.push_back({(266+.12*j)*cos(a),174+(85+.1*j)*sin(a)-14*cos(a)});}
  if(circle.size()>1)poly(circle,darkred,9);pop();
  text("一年后，",957,287,106,ink,han);
  text("成绩只看",957,477,135,ink,han,0,arrive((u-.45)*1.35));
  double v=arrive((u-1.39)*1.26);
  text("银行余额",948,711+51*(1-v),196,darkred,han,0,v,817);
  box(957,872,810*ease(1.7,3.5,u),9,ink);
}
void record(double u){
  grid(cream,.054,78);
  double v=arrive(u*.8);
  for(int i=0;i<18;i++){
    vector<P> q;
    for(int j=-12;j<=120;j++){
      double x=j/100.,y=865-617*(.26*x+.74*x*x)+19*sin(33*x+.069*i)+11*sin(141*x-.09*u);
      q.push_back({x*1670+90,y+11*i});}
    poly(q,i?cream:red,i?1:2,i?.09:.54);}
  text("此前最高分",960,238,94,cream,han,.5);
  push(960,525,0,.86+.14*v);
  text("$",-699,0,284,red,heavy);
  text("16,843",-477,7,313,cream,heavy,0,1,1158);pop();
  double pos=296+1334*arrive(u/2.1);
  line(297,725,pos,725,red,5);star(pos,725,73);
  text("Gemini 4 Neon",907,844,57,cream,heavy,1);
  line(955,812,955,873,red,3);
  text("多局平均年末余额",1008,844,50,cream,han);}
void chips(double u){
  double v=arrive(u*1.35);
  double xx=1332+350*(1-v);
  push(xx,561+11*sin(u*1.8),.155-.044*sin(u*1.51),.88+.025*u);
  for(int i=0;i<18;i++){
    push(0,0,i*.13+.05*u);oval(0,0,421,244,cream,1.2,.11);pop();}
  glow(0,30,518,red,.38);
  vector<P> bag;
  for(int j=0;j<=28;j++)bag.push_back({-260.+j*18.5,-324.+9*(j%2)});
  bag.insert(bag.end(),{{240,-250},{263,-45},{240,243}});
  for(int j=28;j>=0;j--)bag.push_back({-260.+j*18.5,324.-9*(j%2)});
  bag.insert(bag.end(),{{-242,236},{-263,-65},{-241,-252}});
  poly(bag,red,0);bag.push_back(bag[0]);poly(bag,hot,2);
  for(int i=-1;i<=1;i+=2){
    for(int j=-246;j<247;j+=7)line(j,i*307,j*.975,i*273,ink,1,.55);
    for(int j=0;j<9;j++){
      line(i*(245-j*13),-265,i*(210-j*9),-180+j*8,cream,1.2,.45);
      line(i*(245-j*13),265,i*(210-j*9),166-j*9,ink,2,.63);}
    line(-243,i*269,243,i*269,ink,2);}
  text("BBQ   •   CRISPS",0,-204,32,ink,mono,.5);
  push(0,-59,-.17);
  box(-243,-89,486,178,ink);
  text("CHIPS",0,0,126,cream,heavy,.5,1,422);
  pop();
  for(int i=0;i<3;i++){
    push(-80+72*i,144-7*i,-.51+i*.51);
    oval(0,0,61,85,cream,0);oval(0,0,61,85,ink,2);
    for(int j=-50;j<=50;j+=10){double h=sqrt(1-j*j/3721.)*83;line(j,-h,j,h,darkred,2,.6);}
    pop();}
  pop();
  text("线索藏在更早的一局",134,235,69,cream,han);
  text("GPT-6.2",126,403,167,red,heavy);text("Astra",126,572,146,cream,heavy);
  line(134,699,844,699,cream,2,.4);
  text("第 7 天，卖薯片。",134,805,82,cream,han,0,arrive((u-.64)*1.2));
  if(u>=2){push(1584,795,-.133,1+.23*(1-arrive((u-2)*1.6)));box(-200,-86,400,172,cream);rect(-188,-74,376,148,ink,2);
    text("$2.25",0,0,102,ink,heavy,.5);pop();}
}
void comparison(double u){
  grid(cream,.045,69);
  double start=arrive(u*1.7);
  text("此前最高分",134,198,66,cream,han);text("$16,843",1770,196,75,cream,heavy,1);
  box(135,269,29,54,cream);
  text("这一单的销售额",134,424,66,cream,han);text("$875,000",1770,422,75,red,heavy,1);
  for(int i=0;i<52;i++){
    double v=sat(start*52-i);
    box(135+31.55*i,495,29*v,54,red,.93);
  }
  double v=arrive((u-1.24)*1.3);
  text("约为前者的",137,751,79,cream,han,0,v);
  text("52",586,748,210,red,heavy,0,v);text("倍",873,771,91,cream,han,0,v);
  if(u>5.38){
    double t=arrive((u-5.38)*2.3);push(1421,747+34*(1-t),-.045);fade(t);
    box(-354,-92,708,184,cream);
    text("谁买的？",0,0,116,ink,han,.5);
    pop();}
}
void plate(double t){
  double b=t*tempo/60;
  bool light=paperBeat(b);
  RGB bg=light?0xf7f0e2:0x0b090b,k=light?ink:cream,accent=light?darkred:red;
  box(0,0,W,H,bg);push();
  if(b<8)headline(b);
  else if(b<16)handover(b-8);
  else if(b<24)initial(b-16);
  else if(b<32)duties(b-24);
  else if(b<40)scoring(b-32);
  else if(b<48)record(b-40);
  else if(b<56)chips(b-48);
  else if(b<64)specimen(b-56);
  else if(b<72)pricing(b-56);
  else if(b<80)sold(b-56);
  else comparison(b-80);
  pop();
  if(b>=8){
    box(0,0,W,94,bg,.975);
    box(0,978,W,102,bg,.975);
    line(88,93,1832,93,k,1,.44);line(88,978,1832,978,k,1,.44);
    box(88,45,14,14,accent);
    text("VENDING-BENCH 2",123,52,25,k,mono);
    text(b<40?"ANDON LABS    /    SIMULATION":b<48?"PREVIOUS RECORD    /    MEAN":"GPT-6.2 ASTRA    /    SIMULATION",1830,52,25,k,mono,1);
    if(b>=80)text("VOXEL REVOLUTION    /    KEVIN MACLEOD    /    INCOMPETECH.COM    /    CC BY 4.0    /    EXCERPT",88,1021,20,k,mono);
    else text(b<48?"ANDON LABS     /     VENDING-BENCH 2":"GPT-6.2 ASTRA     /     模拟经营",88,1021,24,k,han);
    text(b<48?"TEST  /  365 DAYS":b<56?"DAY 07":b<72?"DAY 61":"DAY 66",1832,1021,24,k,mono,1);
    if(b<80)for(int i=0;i<8;i++)box(829+34*i,1013,24,12,accent,i<=fmod(b,8.)?1:.2);
  }
  box(0,0,W,H,ink,ease(87.07,88,b));
}
