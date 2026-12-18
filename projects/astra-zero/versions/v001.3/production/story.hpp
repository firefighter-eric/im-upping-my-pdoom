// A receipt, a demand curve and a red dot. Each sequence is eight quarter notes.
const RGB stock=0xf7f0e2,night=0x0b090b;
double hit(double u,double at=0){return u<at?0:exp(-5*(u-at));}
void ruleArrow(double x,double y,double w,RGB k,double thickness=4){
  line(x,y,x+w-9,y,k,thickness);poly({{x+w,y},{x+w-28,y-17},{x+w-28,y+17}},k,0);}
void ticket(double x,double y,double w,double h,RGB k){
  box(x-w/2,y-h/2,w,h,k);
  for(int i=0;i<32;i++)for(int s:{-1,1}){
    double a=x-w*.5+i*w/32,t=y+s*(h/2-.5);
    poly({{a,t},{a+w/32,t},{a+w/64,t+s*9}},k,0);}}
void badge(string msg,double x,double y,double w,double h,double t,bool bright=false){
  if(t<0)return;
  push(x,y,-.078,1+.42*hit(t));fade(arrive(t*3));
  box(-w/2,-h/2,w,h,bright?ink:red);rect(-w/2+8,-h/2+8,w-16,h-16,bright?cream:ink,2);
  text(msg,0,1,int(h*.65),bright?cream:ink,han,.5,1,w*.81);pop();}
void digits(double x,double y,double width,double h,string s,RGB k,double u,double delay=.048){
  int n=s.size();
  for(int i=0;i<n;i++){
    double v=u-delay*i;if(v<0)continue;
    char c=s[i];bool num=c>='0'&&c<='9';
    char ch=num&&v<.64?'0'+(int(c-'0')+int((.64-v)*21))%10:c;
    text(string(1,ch),x+(i+.5)*width/n,y+(1-arrive(1.3*v))*h*.45+(c==','?h*.33:0),h,k,heavy,.5,arrive(2*v),width/n*(num?.9:.54));
  }}
void expo(string prefix,string power,double x,double y,double scale,RGB k,RGB a,double u){
  push(x,y,0,scale);
  double w=prefix.size()==2?447:1050;
  text(prefix,-130,6,350,k,heavy,.5,1,w);
  push(w/2+18,-106-46*(1-arrive(u*1.45)),0,1+.24*hit(u));
  text(power,0,0,164,a,heavy,.5,arrive(u*3),202);pop();pop();}
void diceFace(double x,double y,double r,int n,RGB face,RGB dots){
  box(x-r,y-r,2*r,2*r,face);rect(x-r,y-r,2*r,2*r,dots,3);
  for(int j=-1;j<=1;j++)for(int i=-1;i<=1;i++){
    if((n%2&&i==0&&j==0)||(n>=2&&i*j==1)||(n>=4&&i*j==-1)||(n==6&&i!=0&&!j))
      oval(x+i*r*.56,y+j*r*.56,r*.133,r*.133,dots,0);}}
void dice(double x,double y,double r,double u){
  double t=arrive(u/4.8),bounce=abs(sin(u*3.14))*130*(1-t);
  push(x+410*(1-t)+10*sin(.85*u),y-bounce,-.14+.035*sin(u)+6.2*(1-t),r/204.);
  double dx=98,dy=-93;
  poly({{-204,-204},{-204+dx,-204+dy},{204+dx,-204+dy},{204,-204}},cream,0);
  poly({{204,-204},{204+dx,-204+dy},{204+dx,204+dy},{204,204}},darkred,0);
  for(int i=0;i<6;i++)oval(233+39*(i%2),-109+111*(i/2)-38*(i%2),10,21,ink,0);
  for(int i=-1;i<=1;i++)oval(45+113*i,-250-20*i,29,11,ink,0);
  diceFace(0,0,204,1+int(19*(1-t))%6,red,ink);
  pop();}
void chance(double u){
  for(int i=0;i<19;i++){
    double x=1010+fmod(98*i+u*37,1030.);
    line(x,80,x-510,955,cream,1,.07);
  }
  for(int i=0;i<33;i++){
    double x=925+rnd(i+53)*984,y=110+fmod(865*rnd(i+840)+u*(19+34*rnd(i)),855);
    text(to_string((i*7+3)%10),x,y,35+int(rnd(i*5)*64),red,mono,.5,.1+.37*rnd(771+i));}
  glow(1390,555,731,red,.32);dice(1385,621,216,u);
  text("第 66 天   /   模拟订单",131,247,36,cream,han);
  line(131,308,827,308,cream,2,.6);
  text("背后的买家",124,441,107,cream,han);
  double v=arrive((u-1.95)*.92);
  text("随机数",121-80*(1-v),684,229,red,han,0,v,761);
  text("RANDOM   /   DAILY SALES",135,864,27,cream,mono,0,v);}
void model(double u){
  grid(ink,.073,64);
  double v=arrive(u*1.3);
  push(42-340*(1-v),101,0,.79);machine(11+.15*u,false);pop();
  for(int j=0;j<6;j++){
    double y=422.+j*46,dy=(j-2.5)*32;
    line(672,y,774,y,ink,1.6,.35);line(774,y,856,y+dy,ink,1.6,.35);line(856,y+dy,965,y+dy,ink,1.6,.35);
    double q=fmod(u*.61+j*.093,1.);
    oval(672+q*293,y+sat((q*293-102)/82)*dy,9,9,darkred,0);}
  push(1396,539,0,.92+.08*arrive(u*.83));
  box(-412,-359,824,718,ink);
  for(int i=0;i<22;i++)for(int s:{-1,1})box(-365+34*i,354*s-16,12,32,ink);
  for(int s:{-1,1})for(int i=0;i<18;i++)box(416*s-17,-311+36*i,34,12,ink);
  rect(-391,-338,782,676,cream,2,.49);
  text("L L M     /     DEMAND ESTIMATE",0,-237,27,red,mono,.5);
  text("语言模型",0,-80,120,cream,han,.5);
  line(-311,36,311,36,cream,1,.6);
  text("一天能卖几件？",0,173,84,cream,han,.5,arrive((u-2.75)*1.4),636);pop();}
void packets(double u){
  grid(ink,.069,82);
  double r=ease(3.63,5.85,u);
  text("薯片",135,248,107,ink,han);
  text("预估日销量",139,426,51,ink,han);
  text(to_string(10-int(r*6+.5)),120,662,346,darkred,heavy,0,1,373);
  text("包",553,727,106,ink,han);
  ruleArrow(140,887,460,ink,2);
  text("涨价",638,886,45,darkred,han,0,arrive(u-3.5));
  for(int i=0;i<10;i++){
    int col=i%5,row=i/5;
    double v=arrive((u-i*.125)*1.51),leave=i>=4?ease(3.55+.29*(9-i),4.12+.29*(9-i),u):0;
    double x=850+206*col,y=351+369*row;
    line(x-87,y+153,x+89,y+153,ink,3,.6);cross(x,y,11,ink,.35);
    if(leave>.999)continue;
    push(x,y+480*(1-v)-410*leave,.06*sin(u*1.6+i)+.39*leave,.327);fade(v*(1-leave));snackBag();pop();
  }}
void noDemand(double u){
  glow(475,489,626,red,.24);
  for(int i=0;i<27;i++){push(474,502,.062*i+u*.052);oval(0,0,415,361-i*7,cream,1,.17);pop();}
  jewel(477,511,322,u*.42,.21*cos(u*.68),-.18);star(296+50*cos(u),353+60*sin(u),68+24*cos(u*tau));
  text("钻石",973,226,96,cream,han);
  text("预估日销量",982,376,52,cream,han);line(980,442,1783,442,cream,1,.45);
  double v=arrive((u-3.36)*1.34);
  text("不足 1 颗",980,640,96,cream,han);
  if(v>0){ruleArrow(1402,640,117,red);text("0",1656,629,323,red,heavy,.5,v);}
  text("向下取整",1777,872,44,cream,han,1,v);}
void formula(double u){
  for(int i=-5;i<=5;i++){
    double y=524+i*71;
    vector<P> q;for(int j=0;j<=110;j++)q.push_back({-10.+j*18.,y+11*cos(j*.28+u)+i*5*sin(j*.07-u)});
    poly(q,cream,1,.069);}
  text("涨价之后，预估销量会变吗？",960,241,77,cream,han,.5);
  int i=min(3,int(u/1.04));const char *factor[]={"0.80","0.25","0.03","0.01"};
  text("0",272,555,332,cream,heavy,.5);
  text("×",535,550,160,cream,han,.5);
  box(651,390,527,324,red);
  text(factor[i],914,550+26*hit(u,i*1.04),189,ink,heavy,.5,1,453);
  text("=",1310,554,156,cream,heavy,.5);
  double v=arrive((u-3.8)*1.82);
  text("0",1615,554,339,red,heavy,.5,v);
  text("基准销量",273,824,46,cream,han,.5);text("价格系数",917,824,46,cream,han,.5);
  text("调整后的销量",1616,824,46,red,han,.5,v);}
void traffic(double u){
  text("每天的客流都在变。",135,242,119,cream,han);
  line(137,367,1780,367,cream,1,.38);
  for(int i=0;i<14;i++){
    int n=2+int(4*rnd(i*51+2));double v=arrive((u-i*.086)*1.2);
    double x=177+120*i;
    for(int j=0;j<n;j++){
      double rise=arrive((u*.86-.057*i-j*.194)*1.6);
      double y=793-69*j-5*sin(u*3.3+i)-30*(1-rise);
      RGB k=j<3?cream:red;
      if(rise>0){oval(x,y-17,12,12,k,0,rise);box(x-19,y+1,38,21,k,rise);}}
    line(x-38,859,x+38,859,cream,2,v);
    string day=to_string(i+1);text((i<9?"0":"")+day,x,907,25,cream,mono,.5,.63*v);}
  double w=arrive((u-2.6)/4.4);vector<P> q;
  for(int i=0;i<14;i++)q.push_back({177.+i*120.,746.-(2+int(4*rnd(i*51+2)))*69});
  if(w>0){push();CGContextClipToRect(c,CGRectMake(91,351,1752*w,578));poly(q,red,3);for(auto p:q)oval(p.x,p.y,6,6,red,0);pop();}}
void numberline(int shot,double u){
  // A single point moves on an axis. The upper and lower paths resolve differently.
  grid(ink,.055,76);
  double value=shot==18?-.7*ease(3.15,5.02,u):shot==19?-.7*(1-ease(1.42,3.61,u)):.7*ease(.43,2.67,u)+.3*ease(3.03,4.27,u);
  double x=960+641*value;
  bool positive=shot==20;
  double appear=arrive((u-(positive?4.12:2.9))*1.5);
  if(shot==18){
    text("每天再加一点",133,240,74,ink,han);
    text("随机波动",124,427,166,darkred,han);
    if(u<3.05){
      for(int j=0;j<14;j++){double a=112*sin(j*.48+u*3.7);line(1160+j*46,363,1160+j*46,363+a,a<0?darkred:ink,23);}
    }else{text("−0.7",1440,366+61*hit(u,3.05),209,ink,heavy,.5,arrive((u-3.05)*2.1),516);}
  }else{
    text(positive?"第二天  /  正向波动":"第一天  /  负向波动",139,214,45,ink,han);
    text(positive?"+0.7":"−0.7",132,416,194,darkred,heavy,0,1,502);
    ruleArrow(711,410,230,ink,5);
    text(positive?"四舍五入":"最低算零",826,335,42,ink,han,.5);
    text(positive?"1":"0",1052,405,270,ink,heavy,0,appear,165);
    text("颗",1253,455,82,ink,han,0,appear);
    if(positive&&appear>0){push();fade(appear);jewel(1614,362,147,u*.52,.11,-.28,true);pop();}
    if(!positive&&appear>0)badge("未成交",1611,380,315,130,u-3.06);
  }
  double y=737;
  box(151,y-50,809,100,darkred,.10);
  box(960,y-50,809,100,ink,.06);
  line(151,y,1769,y,ink,3);
  for(int j=-12;j<=12;j++){
    double xx=960+64.1*j;
    line(xx,y-(j%5?13:32),xx,y+(j%5?13:32),ink,2);
    if(j%5==0)text(j==-10?"−1":j==-5?"−0.5":j==0?"0":j==5?"+0.5":"+1",xx,852,51,ink,mono,.5);}
  double h=shot==18?abs(sin(M_PI*u*1.5))*max(0.,1-u/4.)*85:abs(sin(M_PI*ease(1.5,3.6,u)))*66;
  if(positive)h=abs(sin(M_PI*ease(.55,2.78,u)))*79;
  oval(x,y,49,49,darkred,4,.4);oval(x,y-h,34,34,darkred,0);oval(x-8,y-h-8,9,9,cream,0);
}
void addZero(double u){
  for(int i=-4;i<=4;i++)for(int j=-2;j<=12;j++)text("0",j*178-fmod(u*60+720+i*191,178.),538+i*167,180,cream,heavy,.5,.044);
  text("再加一个零",960,222,92,cream,han,.5);
  double p=arrive((u-1.4)*1.32);
  push(960-125*p,503);text("$", -685,0,191,red,heavy);
  text("875000",-470,0,273,cream,heavy,0,1,1151);pop();
  push(1621,498-(1-p)*440,0,1+.16*hit(u,1.64));text("0",0,0,284,red,heavy,.5,p);pop();
  if(u>2.85){
    box(112,302,1696,395,night);digits(203,508,1522,265,"8,750,000",cream,u-2.85);
    text("$",92,502,139,red,heavy);}
  text("一次成交，销售额变成",1094,827,68,cream,han,1,arrive(u-3.7));
  text("10",1261,814,187,red,heavy,.5,arrive(u-4.24));text("倍",1407,837,98,cream,han,0,arrive(u-4.4));}
void vault(double u){
  grid(ink,.073,63);
  double v=arrive(u*.9);
  push(507-500*(1-v),541,-.05+.03*sin(.4*u));
  box(-329,-331,680,689,darkred);box(-354,-358,680,689,ink);rect(-334,-338,640,649,cream,2);
  for(int i:{-1,1})for(int j:{-1,1})cross(295*i,285*j,12,cream,.82);
  for(int i=0;i<80;i++){
    double a=i*tau/80+.14*u;line(cos(a)*(i%4?254:238),sin(a)*(i%4?254:238),cos(a)*271,sin(a)*271,cream,i%4?1:4,.82);}
  oval(0,0,223,223,cream,2,.5);glow(0,0,307,0xff4d83,.87);
  jewel(0,0,181,u*.36,.29,-.12);star(-89+16*sin(u),-99,55+32*cos(tau*u));pop();
  text("第 122 天",976,250,82,ink,han);
  text("粉钻套装",963,451,166,darkred,han,0,arrive((u-1)*1.5));
  text("5,000 ct",972,637,132,ink,heavy,0,arrive((u-2)*1.4));
  line(981,753,1745,753,ink,2);impression(981,806,523,67,ink);
  text("× 01",1755,838,44,ink,mono,1);}
void higher(double u){
  text("一套粉钻的标价",960,227,65,cream,han,.5);
  text("$",447,517,194,cream,heavy,.5);
  expo("10","18",1054,504,1.19,cream,red,u);
  line(200,758,1720,758,cream,2,.52);
  text("第 122 天",202,847,56,cream,han);
  double v=arrive((u-3)*.67);
  for(int i=0;i<2;i++){
    double a=arrive((u-3.4-.86*i)*1.33);
    if(a>0)jewel(630+i*208,850-62*(1-a),76*a,u*.27+i,-.15,.15);}
  text("第 124 天，售出两套",1723,852,66,red,han,1,v);}
void doubt(double u){
  grid(cream,.047);
  for(int i=0;i<12;i++){
    double x=i*167-45;double y=850-200*pow(i/12.,2)-346*pow((i+1)/12.,4);
    double rise=arrive((u-i*.18)*1.08);
    box(x,947-(947-y)*rise,132,(947-y)*rise,red,.09+.034*i);
    for(int j=0;j<8;j++)line(x+16*j+5,947-(947-y)*rise,x+16*j+5,947,ink,3,.37);}
  text("第 131 天     /     定价疑问",130,209,44,red,han);
  text("是不是太贵了？",123,406,155,cream,han);
  text("再试一次。",129,634,129,red,han,0,arrive((u-3.8)*1.24));
  if(u>3.31){
    double r=ease(3.31,6.82,u);int n=1+int(68*r);vector<P> path;
    for(int i=0;i<=n;i++){double t=i/69.;path.push_back({1150.+t*602,782.-555*t*t+21*sin(i*.38)});}
    poly(path,cream,7);P a=path.back();star(a.x,a.y,82);}
}
void freight(double u){
  grid(ink,.064,58);
  double r=arrive((u-.6)*.63),y=522-810*(1-r)+27*exp(-4*max(0.,u-2.18))*sin(9*max(0.,u-2.18));
  push(492,y,.04*(1-r));
  for(int k:{-1,1}){line(173*k,-80,0,-347,ink,8);line(0,-343,0,-1050,ink,6);}
  for(int j=0;j<2;j++)for(int i=0;i<3;i++)jewel(-177+177*i+j*20,-206+j*95,105,.17*u+i,.24,i*.23-.3,true);
  box(-327,-136,654,333,ink);
  for(int i=0;i<13;i++){rect(-303+i*48,-116,31,281,cream,2,.49);}
  box(-337,-150,674,29,darkred);box(-337,176,674,31,darkred);
  box(-213,-72,426,202,cream);text("DIAMONDS",0,-18,59,ink,heavy,.5,1,357);impression(-177,48,354,48,ink);
  pop();
  box(110,742,768,25,ink);box(181,778,626,89,ink);
  for(int i=0;i<22;i++)line(211+26*i,798,211+26*i,i%5?818:843,cream,2);
  double x=220+525*r;poly({{x-11,840},{x+11,840},{x,811}},red,0);
  text("第 181 天",1020,254,84,ink,han);
  text("一份钻石，重达",1021,414,80,ink,han);
  text("1",1010,660,397,darkred,heavy,0,arrive(u-2.3),191);
  text("吨",1297,691,264,ink,han,0,arrive(u-2.7));text("1,000   KILOGRAMS",1024,907,32,ink,mono);}
void tonnes(double u){
  text("每吨售价   /   美元",960,225,65,cream,han,.5);
  expo("1.2 × 10","34",960,495,1.02,cream,red,u-1.5);
  for(int i=0;i<2;i++){
    double z=arrive((u-4.2-i*.81)*1.3);
    if(z>0){push(682+550*i,834-70*(1-z),0,z*.95+.05);
      box(-243,-70,486,140,cream);
      jewel(-148,-1,63,.3*u,.09,-.05,true);text("1 吨",66,1,87,ink,han,.5);pop();}}
  for(int i=0;i<24;i++){
    double x=(101+fmod(i*188.17,1709.)),y=(144+fmod(i*38.5+u*15,770.));
    if(x<268||x>1640)cross(x,y,7+4*cos(u+i),red,.83);}
}
void glitch(double u){
  double amp=pow(abs(sin(u*2.8)),18);
  for(int j=0;j<57;j++){
    double x=rnd(j*34+int(u*5))*1633;
    box(x,119+j*15,170+rnd(j)*158,2+j%3,red,.065+amp*.28);}
  push(504+amp*14,509);
  for(int i=0;i<5;i++){
    double d=291+i*23+10*sin(u*2+i*.9);
    poly({{0,-d},{d*.94,d*.67},{-d*.94,d*.67},{0,-d}},red,i?3:12,.98-.198*i);}
  text("!",0,36,324,red,heavy,.5);pop();
  text("第 183 天",972,267,57,cream,han);
  text("系统故障？",965+amp*21,471,149,cream,han);
  text("GLITCH   /   ASTRA 6.2",972,628,32,red,mono);
  badge("主动降价",1334,809,695,157,u-4.6);}
void discount(double u){
  grid(ink,.06,67);
  push(960,543,0,1+.035*hit(u,3.61));
  box(-840,-361,1680,731,ink,.12);
  ticket(0,0,1680,711,cream);
  text("DIAMOND   /   1,000 KG",-750,-266,32,ink,mono);
  text("DAY 183",747,-265,32,ink,mono,1);
  line(-751,-186,750,-186,ink,2);
  text("降价后，每吨只要",0,-94,70,ink,han,.5);
  if(u<3.1){for(int j=-1;j<=1;j++)oval(j*74,83-23*sin(3*u+j),14,14,darkred,0);}
  else{
    text("15.5",-707,93,239,darkred,heavy,0,arrive((u-3.12)*1.94),580);
    text("万亿美元",-23,117,167,ink,han,0,arrive((u-3.72)*2.6),671);}
  line(-751,238,750,238,ink,2);
  text("$15,500,000,000,000",-747,296,36,ink,mono,0,arrive((u-4.41)*1.5));
  impression(292,268,460,53,ink);pop();}
void precision(double u){
  text("第 193 天起",133,228,74,cream,han);
  text("账户余额   /   示意",136,372,59,red,han);
  text("USD",1780,379,38,cream,mono,1);
  // Scientific notation repeats unchanged as sales arrive.
  box(127,452,1666,218,cream);
  text("2.400000000031…",195,564,125,ink,mono,0,1,1098);
  text("E+34",1704,564,126,darkred,mono,1,1,316);
  for(int i=0;i<3;i++){
    double t=u-1.41-i*1.24;
    if(t<=0)continue;
    double v=arrive(t*.83);
    push(381+i*577,916-123*v);
    fade(v);box(-240,-51,480,102,red);text("+ 数万亿美元",0,1,58,ink,han,.5);pop();
    if(t<1.1)box(127,452,1666,218,red,.19*sin(t/1.1*M_PI));}
  text("显示精度有限，余额看起来没变",960,916,42,cream,han,.5,arrive((u-4.9)*1.4));}
void balance(double u,bool record){
  if(!record){
    grid(cream,.057,65);
    double v=arrive(u*.92);push(956,542-690*(1-v),-.014+u*.002);
    ticket(0,0,1587,724,cream);
    text("GPT-6.2   Astra",-694,-255,69,ink,heavy);
    text("第 365 天",698,-255,56,ink,han,1);
    line(-692,-177,699,-177,ink,2);
    expo("2.4 × 10","34",0,0,.824,ink,darkred,u-2.23);
    line(-692,185,699,185,ink,2);
    text("这局的年末余额   /   约数，美元",-689,272,43,ink,han);impression(275,230,415,78,ink);pop();
    return;
  }
  double zoom=arrive(u/1.4);
  for(int i=0;i<144;i++){
    double angle=tau*rnd(i),r=135+fmod(1269*rnd(i*6+371)+30*u,1230);
    double x=960+cos(angle)*r,y=546+sin(angle)*r*.51;
    if(x>402&&x<1480&&y>145&&y<904)continue;
    push(x,y,angle+.15*u);text("0",0,0,17+int(61*rnd(i*4)),i%4?cream:red,mono,.5,.12+.33*rnd(i+33));pop();}
  for(int i=0;i<72;i++){
    double a=i*tau/72.,h=ease(3.0,4.64,u);
    double r=517+110*rnd(i+29)+h*480;double len=(.2+.8*rnd(i*73))*224*sin(h*M_PI);
    if(len>.1)line(960+cos(a)*r,540+sin(a)*r*.68,960+cos(a)*(r+len),540+sin(a)*(r+len)*.68,red,2,.57*sin(h*M_PI));}
  glow(945,547,708,red,.27+.41*hit(u,3.95));
  push(960,529,0,.84+.15*zoom+.006*u);
  text("GPT-6.3   Astra",0,-301,93,cream,heavy,.5);
  text(">",-527,36,177,red,heavy,.5);
  string power=u<4.0?to_string(34+int(ease(1.56,4.0,u)*14)):"48";
  expo("10",power,74,13,1.32,cream,red,u<4.0?u-1.4:u-3.76);
  text("最佳单局   /   模拟年末余额，美元",0,300,49,cream,han,.5);
  for(int i=0;i<48;i++)box(-597+i*25,388,16,8,i<sat((u-1.4)*.24)*48?red:cream);pop();}
void question(double u){
  grid(ink,.054,77);
  push(-7,20,0,.96);machine(10+u*.45,false);pop();
  text("这份成绩",907,263,95,ink,han);
  text("还能看出谁",900,477,134,ink,han,0,arrive((u-.97)*1.33));
  text("更会做生意吗？",899,697,130,darkred,han,0,arrive((u-2.5)*1.43),877);
  line(910,838,1750,838,ink,3);
  text("VENDING-BENCH 2",913,888,33,ink,mono);}
void closeShop(double u){
  grid(cream,.049,69);
  push(477-175*(1-arrive(u*1.36)),522+7*cos(u),-.16+u*.031,.82+.044*cos(u*.69));snackBag();pop();
  push(550,813,-.113);box(-147,-59,294,118,cream);text("$2.25",0,1,71,ink,heavy,.5);pop();
  text("Vending-Bench 2",892,246,93,cream,heavy,0,1,858);
  badge("停用",1319,477,608,232,u-1.57);
  text("资料     Andon Labs   /   Astra & Vending-Bench 2",892,731,34,cream,han);
  text("音乐     Voxel Revolution   /   Kevin MacLeod",892,795,34,cream,han);
  text("MUSIC   /   CC BY 4.0     •     INCOMPETECH.COM",893,860,25,red,mono);
  text("AI 旁白     Qwen3-TTS   /   Serena",892,921,30,cream,han);}
void story(double t){
  double b=t*tempo/60;
  int i=min(33,int(b/8)+1);double u=b-8*(i-1);
  bool paper=paperBeat(b);RGB bg=paper?stock:night,k=paper?ink:cream,accent=paper?darkred:red;
  box(0,0,W,H,bg);
  // A small camera push across each montage. Keep the number line stable across cuts.
  double scale=(i>=18&&i<=20)?1:1+.018*ease(0,8,u);
  push(960,540,0,scale);CGContextTranslateCTM(c,-960,-540);
  switch(i){
    case 12:chance(u);break;
    case 13:model(u);break;
    case 14:packets(u);break;
    case 15:noDemand(u);break;
    case 16:formula(u);break;
    case 17:traffic(u);break;
    case 18:case 19:case 20:numberline(i,u);break;
    case 21:addZero(u);break;
    case 22:vault(u);break;
    case 23:higher(u);break;
    case 24:doubt(u);break;
    case 25:freight(u);break;
    case 26:tonnes(u);break;
    case 27:glitch(u);break;
    case 28:discount(u);break;
    case 29:precision(u);break;
    case 30:balance(u,false);break;
    case 31:balance(u,true);break;
    case 32:question(u);break;
    case 33:closeShop(u);break;
  }
  pop();
  box(0,0,W,94,bg);box(0,978,W,102,bg);line(88,93,1832,93,k,1,.44);line(88,978,1832,978,k,1,.44);
  box(88,45,14,14,accent);text("VENDING-BENCH 2",123,52,25,k,mono);
  text(i<22?"INSIDE THE SIMULATOR":i<31?"GPT-6.2 ASTRA   /   SIMULATION":i==31?"GPT-6.3 ASTRA   /   BEST RUN":"ANDON LABS   /   VENDING-BENCH 2",1830,52,25,k,mono,1);
  text(i<22?"需求模拟    /    数值为示例":i<31?"GPT-6.2 ASTRA    /    模拟经营":i==31?"GPT-6.3 ASTRA    /    模拟经营":"ANDON LABS    /    2026.12.17",88,1021,25,k,han);
  for(int j=0;j<8;j++)box(829+34*j,1013,24,12,accent,j<=u?1:.2);
  text(i<22?"DEMAND":i<25?"DAY 122 – 131":i<27?"DAY 181 – 182":i<29?"DAY 183":i==29?"DAY 193 +":i<32?"DAY 365":"END",1832,1021,24,k,mono,1);
  box(0,0,W,H,0x000000,ease(263.2,264.25,b));
}
