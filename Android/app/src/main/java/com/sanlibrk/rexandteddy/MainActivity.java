package com.sanlibrk.rexandteddy;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.Context;
import android.content.SharedPreferences;
import android.content.res.AssetFileDescriptor;
import android.graphics.*;
import android.graphics.drawable.GradientDrawable;
import android.media.*;
import android.os.*;
import android.view.*;
import android.widget.*;
import org.json.*;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.text.DateFormat;
import java.util.*;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicReference;

/** Android host of the same Build 5 Swift simulation. Canvas is presentation
 * only; all movement, hazards, scoring and room completion come from JNI. */
public final class MainActivity extends Activity {
    static { System.loadLibrary("rexjni"); }
    static native byte[] nativeRequest(String cmd,String arg,int n,double elapsed,int held,int taps);
    static native void nativeStep(double elapsed,int held,int taps);
    static native byte[] nativeSnapshot();
    static synchronized JSONObject invoke(String cmd,String arg,int n,double elapsed,int held,int taps) {
        return decode(nativeRequest(cmd,arg,n,elapsed,held,taps));
    }
    static JSONObject decode(byte[] data) {
        if(data==null)throw new IllegalStateException("Swift engine returned no state");
        try{return new JSONObject(new String(data,StandardCharsets.UTF_8));}
        catch(JSONException e){throw new IllegalStateException("Swift engine invalid state",e);}
    }
    static final int LEFT=1,RIGHT=2,JUMP=4,INTERACT=8,FIRE=16,SWAP=32;
    final int GOLD=0xFFF7D49A, INK=0xF4162135, BLUE=0xFF293F57, WHITE=0xFFF8F2E4;
    FrameLayout root,overlay,controls; LinearLayout panel; volatile GameView world;
    TextView hud,hint; Button pauseBtn,interactButton,fireButton,swapButton,skillButton;
    JSONObject locale,english,snapshot,catalog;
    final Map<String,Bitmap> images=new HashMap<>();
    SharedPreferences prefs; Audio audio;
    volatile boolean inGame=false, paused=false, foreground=false;
    volatile int held=0;
    final AtomicInteger taps=new AtomicInteger();
    int stageIndex=0,heroIndex=0;
    String renderedPhase="",renderedMode="",screen="menu";
    int renderedRoom=-1;
    // Separate physics and presentation. JNI simulation remains at the
    // original fixed step; expensive JSON snapshots are requested only when
    // the previous snapshot and canvas submission can be consumed.
    HandlerThread simulationThread;
    Handler simulationHandler;
    final AtomicReference<JSONObject> pendingSnapshot=new AtomicReference<>();
    volatile JSONObject simulationState;
    long lastSimulation=0;
    final Timing simTiming=new Timing("physics JNI callback"),snapshotTiming=new Timing("snapshot + decode");
    static final class Timing {
        final String name; final double[] ms=new double[120];
        int count;long first,last;
        Timing(String name){this.name=name;}
        synchronized void record(long elapsed,long now){
            if(count==0)first=now;last=now;ms[count++]=elapsed/1e6;
            if(count==ms.length)flush();
        }
        synchronized void flush(){
            if(count<2){count=0;return;}
            double[] data=Arrays.copyOf(ms,count);Arrays.sort(data);
            double hz=(count-1)*1e9/Math.max(1,last-first);
            android.util.Log.i("RexPerf",String.format(Locale.US,"%s: n=%d submitHz=%.1f p50=%.2fms p90=%.2fms",name,count,hz,data[count/2],data[(int)((count-1)*.9)]));
            count=0;
        }
    }
    static boolean active(JSONObject s){
        if(s==null)return false;
        String phase=s.optString("phase");
        return s.optString("mode").equals("endless")?phase.equals("running"):
            s.optString("mode").equals("story")&&!phase.equals("intro")&&!phase.equals("lost")&&(!phase.equals("finished")||s.optDouble("arrival")>0);
    }
    JSONObject command(String cmd,String arg,int n){
        synchronized(MainActivity.class){
            pendingSnapshot.set(null);lastSimulation=0;taps.set(0);
            simTiming.flush();snapshotTiming.flush();
            JSONObject result=invoke(cmd,arg,n,0,0,0);simulationState=result;return result;
        }
    }
    final Runnable simulationLoop=new Runnable(){
        public void run(){
            long now=System.nanoTime();
            synchronized(MainActivity.class){
                if(foreground&&inGame&&!paused&&active(simulationState)){
                    double dt=lastSimulation==0?1.0/60:Math.min(.066,(now-lastSimulation)/1e9);
                    lastSimulation=now;
                    long start=System.nanoTime();
                    nativeStep(dt,held,taps.getAndSet(0));
                    simTiming.record(System.nanoTime()-start,now);
                    GameView canvas=world;
                    if(pendingSnapshot.get()==null&&(canvas==null||canvas.acceptsSnapshot())){
                        start=System.nanoTime();
                        JSONObject next=decode(nativeSnapshot());
                        snapshotTiming.record(System.nanoTime()-start,now);
                        simulationState=next;pendingSnapshot.set(next);
                    }
                }else{lastSimulation=0;}
            }
            Handler h=simulationHandler;
            if(h!=null)h.postDelayed(this,Math.max(1,16-(System.nanoTime()-now)/1_000_000));
        }
    };
    final Choreographer.FrameCallback frame = new Choreographer.FrameCallback(){
        public void doFrame(long now){
            if(!foreground)return;
            if(inGame && !paused){
                JSONObject next=pendingSnapshot.getAndSet(null);
                if(next!=null){snapshot=next;updateGame(snapshot);}
                else if(world!=null&&world.eventUntil>0&&!active(snapshot)){
                    if(world.eventUntil<=SystemClock.uptimeMillis())world.eventUntil=0;
                    world.requestFrame(snapshot);
                }
            }
            Choreographer.getInstance().postFrameCallback(this);
        }
    };
    @Override public void onCreate(Bundle b){
        super.onCreate(b); fullScreen();
        prefs=getSharedPreferences("rex.settings",MODE_PRIVATE);
        english=readJSON("lang/en.json");
        String lang=Locale.getDefault().getLanguage();
        locale=readJSON("lang/"+lang+".json");
        catalog=command("init",getFilesDir().getAbsolutePath(),0);
        simulationThread=new HandlerThread("RexPhysics",android.os.Process.THREAD_PRIORITY_DISPLAY);simulationThread.start();simulationHandler=new Handler(simulationThread.getLooper());simulationHandler.post(simulationLoop);
        audio=new Audio();
        root=new FrameLayout(this); root.setBackgroundColor(0xFF172137); setContentView(root);
        showSplash();
    }
    @Override public void onWindowFocusChanged(boolean f){super.onWindowFocusChanged(f);if(f)fullScreen();}
    private void fullScreen(){ getWindow().getDecorView().setSystemUiVisibility(5894|View.SYSTEM_UI_FLAG_LAYOUT_STABLE|View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION|View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN); getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);}
    @Override protected void onResume(){super.onResume();foreground=true;Choreographer.getInstance().removeFrameCallback(frame);Choreographer.getInstance().postFrameCallback(frame);if(audio!=null)audio.refresh();}
    @Override protected void onPause(){foreground=false;Choreographer.getInstance().removeFrameCallback(frame);held=0;taps.set(0);if(inGame){pauseGame();} if(audio!=null)audio.stop();super.onPause();}
    @Override protected void onStop(){if(inGame){command("checkpoint","",0);}super.onStop();}
    @Override protected void onDestroy(){foreground=false;inGame=false;Handler h=simulationHandler;simulationHandler=null;if(h!=null)h.removeCallbacksAndMessages(null);if(simulationThread!=null)simulationThread.quitSafely();simTiming.flush();snapshotTiming.flush();if(audio!=null)audio.close();super.onDestroy();}
    @Override public void onBackPressed(){if(inGame){if(paused)resumeGame();else pauseGame();}else if(!screen.equals("menu"))showMenu();else super.onBackPressed();}
    static String repeat(String s,int n){StringBuilder b=new StringBuilder();for(int i=0;i<n;i++)b.append(s);return b.toString();}
    int dp(float v){return (int)(v*getResources().getDisplayMetrics().density+.5f);}
    JSONObject readJSON(String asset){try(InputStream in=getAssets().open(asset)){ByteArrayOutputStream out=new ByteArrayOutputStream();byte[] data=new byte[8192];int n;while((n=in.read(data))>=0)out.write(data,0,n);return new JSONObject(out.toString("UTF-8"));}catch(Exception e){return new JSONObject();}}
    String L(String key){return locale.optString(key,english.optString(key,key));}
    String F(String key,Object...values){
        String s=L(key).replaceAll("%(\\d+\\$)?@","%$1s");
        try{return String.format(Locale.getDefault(),s,values);}catch(Exception e){return s;}
    }
    GradientDrawable bg(int color,float radius){GradientDrawable d=new GradientDrawable();d.setColor(color);d.setCornerRadius(dp(radius));return d;}
    GradientDrawable outlined(int color,int border,float radius){GradientDrawable d=bg(color,radius);d.setStroke(dp(1),border);return d;}
    Button button(String title,Runnable action){
        Button b=new Button(this);b.setText(title);b.setTextColor(WHITE);b.setTextSize(14);b.setAllCaps(false);b.setMaxLines(3);
        b.setPadding(dp(12),dp(6),dp(12),dp(6)); b.setBackground(outlined(BLUE,0xFF52677B,13));b.setMinHeight(dp(42));b.setStateListAnimator(null);
        b.setOnClickListener(v->action.run());return b;
    }
    TextView text(String title,float size,int color,boolean bold){TextView t=new TextView(this);t.setText(title);t.setTextSize(size);t.setTextColor(color);t.setGravity(Gravity.CENTER);if(bold)t.setTypeface(Typeface.create("sans-serif-medium",Typeface.BOLD));return t;}
    void space(LinearLayout l,int h){l.addView(new View(this),new LinearLayout.LayoutParams(1,dp(h)));}
    void append(LinearLayout l,View v){LinearLayout.LayoutParams p=new LinearLayout.LayoutParams(-1,-2);p.bottomMargin=dp(6);l.addView(v,p);}
    LinearLayout column(){LinearLayout l=new LinearLayout(this);l.setOrientation(1);l.setPadding(dp(18),dp(12),dp(18),dp(12));return l;}
    void background(String file){root.removeAllViews();ImageView image=new ImageView(this);image.setImageBitmap(bitmap(file));image.setScaleType(ImageView.ScaleType.CENTER_CROP);root.addView(image,new FrameLayout.LayoutParams(-1,-1));View dim=new View(this);dim.setBackgroundColor(0x66303B50);root.addView(dim,new FrameLayout.LayoutParams(-1,-1));}
    synchronized Bitmap bitmap(String file){if(!images.containsKey(file)){try(InputStream in=getAssets().open("art/"+file)){images.put(file,BitmapFactory.decodeStream(in));}catch(IOException e){throw new IllegalStateException("Missing product art "+file,e);}}return images.get(file);}
    String date(JSONObject o){long d=(long)(o.optDouble("date",0)*1000);return d>0?DateFormat.getDateTimeInstance(DateFormat.MEDIUM,DateFormat.SHORT).format(new Date(d)):L(o.optInt("score",o.optInt("best"))>0?"endless.date.unknown":"endless.date.none");}
    JSONObject record(int index){JSONArray a=catalog.optJSONArray("records");return a==null?new JSONObject():a.optJSONObject(index);}
    void showSplash(){screen="splash";background("main-menu.jpg");LinearLayout card=column();card.setGravity(Gravity.CENTER);
        TextView t=text("Rex and Teddy",34,GOLD,true);append(card,t);ImageView rex=new ImageView(this);rex.setImageBitmap(bitmap("rex.png"));ImageView teddy=new ImageView(this);teddy.setImageBitmap(bitmap("teddy.png"));LinearLayout pair=new LinearLayout(this);pair.setGravity(Gravity.CENTER);
        pair.addView(rex,new LinearLayout.LayoutParams(dp(110),dp(110)));pair.addView(teddy,new LinearLayout.LayoutParams(dp(110),dp(110)));append(card,pair);root.addView(card,new FrameLayout.LayoutParams(-1,-2,Gravity.CENTER));card.setAlpha(0);card.animate().alpha(1).setDuration(500).start();audio.cue("startup");card.postDelayed(()->{if(screen.equals("splash"))showMenu();},950);}
    void showMenu(){
        inGame=false;paused=false;screen="menu";held=0;taps.set(0);catalog=command("catalog","",0);background("main-menu.jpg");
        ScrollView scroll=new ScrollView(this);scroll.setFillViewport(true);LinearLayout main=column(); main.setGravity(Gravity.CENTER);
        LinearLayout header=new LinearLayout(this);header.setGravity(Gravity.CENTER);
        ImageView dino=new ImageView(this);dino.setImageBitmap(bitmap("rex.png"));header.addView(dino,new LinearLayout.LayoutParams(dp(48),dp(48)));
        TextView brand=text("Rex & Teddy",34,WHITE,true);header.addView(brand,new LinearLayout.LayoutParams(0,-2,1));
        ImageView bear=new ImageView(this);bear.setImageBitmap(bitmap("teddy.png"));header.addView(bear,new LinearLayout.LayoutParams(dp(48),dp(48)));append(main,header);
        append(main,text(L("mode.tagline"),15,WHITE,false));
        int latest=catalog.optInt("resume",-1);
        if(latest>=0)append(main,button(L("story.checkpoint.continue"),()->startStory(latest,true)));
        Button story=button(L("mode.story"),()->showStory());story.setBackground(outlined(BLUE,GOLD,14));story.setTextSize(19);append(main,story);
        append(main,text(L("mode.endless"),18,WHITE,true));
        LinearLayout heroes=new LinearLayout(this);
        for(int i=0;i<2;i++){final int index=i;LinearLayout tile=new LinearLayout(this);tile.setOrientation(1);tile.setGravity(Gravity.CENTER);
            String name=i==0?"Rex":"Teddy";
            Button run=button("▶ "+F("mode.best",name,record(i).optInt("score")),()->startEndless(index));run.setContentDescription(L("mode.endless")+" · "+name);run.setTextSize(16);append(tile,run);
            append(tile,text(date(record(i)),12,WHITE,false));
            LinearLayout.LayoutParams cell=new LinearLayout.LayoutParams(0,-2,1);cell.setMargins(dp(3),0,dp(3),0);heroes.addView(tile,cell);}
        append(main,heroes);
        LinearLayout opts=new LinearLayout(this);opts.setGravity(Gravity.CENTER);
        Button sound=button(L("audio.title"),()->soundDialog());Button privacy=button(L("privacy.title"),()->new AlertDialog.Builder(this).setTitle(L("privacy.title")).setMessage(L("privacy.body")).setPositiveButton(L("privacy.close"),null).show());
        for(Button b:new Button[]{sound,privacy}){LinearLayout.LayoutParams cell=new LinearLayout.LayoutParams(0,-2,1);cell.setMargins(dp(3),0,dp(3),0);opts.addView(b,cell);}append(main,opts);
        scroll.addView(main);int width=Math.min(getResources().getDisplayMetrics().widthPixels-dp(30),dp(600));root.addView(scroll,new FrameLayout.LayoutParams(width,-1,Gravity.CENTER));audio.refresh();
    }
    void soundDialog(){boolean[] checks={prefs.getBoolean("music",true),prefs.getBoolean("effects",true)};
        new AlertDialog.Builder(this).setTitle(L("audio.title")).setMultiChoiceItems(new String[]{L("audio.musicOn"),L("audio.effectsOn")},checks,(d,which,checked)->{prefs.edit().putBoolean(which==0?"music":"effects",checked).apply();audio.refresh();}).setPositiveButton(L("privacy.close"),null).show();}
    void showStory(){showStory(1);}
    void showStory(int worldNumber){
        screen="story";catalog=command("catalog","",0);root.removeAllViews();root.setBackgroundColor(0xFF131D2E);
        ScrollView sc=new ScrollView(this);LinearLayout main=column();
        LinearLayout heading=new LinearLayout(this);heading.setGravity(Gravity.CENTER_VERTICAL);heading.addView(button("‹ "+L("mode.home"),()->showMenu()));heading.addView(text(L("mode.story"),24,WHITE,true),new LinearLayout.LayoutParams(0,-2,1));append(main,heading);
        LinearLayout tabs=new LinearLayout(this);
        for(int w=1;w<=3;w++){final int selected=w;Button tab=button(L("story.world."+w),()->showStory(selected));if(w==worldNumber){tab.setBackground(bg(0xFF6B4F26,13));tab.setTextColor(GOLD);}LinearLayout.LayoutParams tp=new LinearLayout.LayoutParams(0,-2,1);tp.setMargins(dp(3),0,dp(3),0);tabs.addView(tab,tp);}append(main,tabs);
        append(main,text(L("story.journey.pick"),14,WHITE,false));
        JSONArray levels=catalog.optJSONArray("stages");int totalCleared=0,totalStars=0,worldCleared=0;
        for(int i=0;i<levels.length();i++){int stars=levels.optJSONObject(i).optInt("stars");totalStars+=stars;if(stars>0){totalCleared++;if(i/10==worldNumber-1)worldCleared++;}}
        append(main,text(F("story.journey.total",totalCleared,30,totalStars),16,GOLD,true));
        JSONArray abilities=catalog.optJSONArray("abilities");
        String next=null;for(String a:new String[]{"moonLeap","emberGuard","moonCompass"})if(!abilities.toString().contains("\""+a+"\"")){next=a;break;}
        if(next!=null){int chapter=next.equals("moonLeap")?3:10,unlockWorld=next.equals("moonCompass")?2:1,stars=next.equals("moonCompass")?3:2;append(main,text(F("story.milestone.next",L("story.milestone."+next+".title"),L("story.world."+unlockWorld)+" · "+F("story.level",chapter)+" · "+F("story.milestone.stars",stars)),14,GOLD,true));}
        else append(main,text(L("story.milestone.allEarned"),14,GOLD,true));
        LinearLayout card=column();card.setBackground(bg(0xFF20324A,18));
        LinearLayout detail=new LinearLayout(this);detail.setGravity(Gravity.CENTER_VERTICAL);
        ImageView photo=new ImageView(this);photo.setScaleType(ImageView.ScaleType.CENTER_CROP);photo.setImageBitmap(bitmap(worldNumber==1?"toy-room.jpg":worldNumber==2?"pillow-forest.jpg":"night-station.jpg"));detail.addView(photo,new LinearLayout.LayoutParams(dp(105),dp(70)));
        LinearLayout info=column();append(info,text(L("story.world."+worldNumber),20,WHITE,true));append(info,text(L("story.journey.world."+worldNumber),13,WHITE,false));append(info,text(F("story.world.progress",worldCleared,10),13,WHITE,false));detail.addView(info,new LinearLayout.LayoutParams(0,-2,1));append(card,detail);
        for(int row=0;row<2;row++){LinearLayout line=new LinearLayout(this);for(int j=0;j<5;j++){int i=(worldNumber-1)*10+row*5+j;JSONObject level=levels.optJSONObject(i);
            int stars=level.optInt("stars");boolean unlocked=level.optBoolean("unlocked");
            String goal=F("story.level",i%10+1);Button b=button(L(level.optString("name"))+"\n"+goal+(unlocked?" · "+repeat("★",stars)+repeat("☆",3-stars):"")+(level.optInt("savedRoom")>0?"  ♥"+level.optInt("savedHearts"):""),()->startStory(i,true));
            b.setContentDescription(goal);b.setTextSize(12);b.setEnabled(unlocked);b.setAlpha(unlocked?1:.55f);
            LinearLayout.LayoutParams cell=new LinearLayout.LayoutParams(0,dp(76),1);cell.setMargins(dp(3),0,dp(3),0);line.addView(b,cell);
        }append(card,line);}append(main,card);
        for(String a:new String[]{"moonLeap","emberGuard","moonCompass"}){boolean earned=abilities.toString().contains("\""+a+"\"");append(main,text(L("story.milestone."+a+".title")+" · "+L(earned?"story.milestone.earned":"story.milestone.locked"),15,GOLD,true));append(main,text(L("story.milestone."+a+".detail"),13,WHITE,false));}
        sc.addView(main);root.addView(sc,new FrameLayout.LayoutParams(-1,-1));audio.refresh();
    }
    void startStory(int stage,boolean resume){
        stageIndex=stage; snapshot=command(resume?"resume":"story","",stage);openGame();
    }
    void startEndless(int hero){heroIndex=hero;snapshot=command("endless","",hero);openGame();}
    void openGame(){
        root.removeAllViews();inGame=true;paused=false;held=0;taps.set(0);screen="game";renderedPhase="";renderedMode="";renderedRoom=-1;
        world=new GameView(this);root.addView(world,new FrameLayout.LayoutParams(-1,-1));overlay=new FrameLayout(this);root.addView(overlay,new FrameLayout.LayoutParams(-1,-1));
        overlay.setOnApplyWindowInsetsListener((view,insets)->{DisplayCutout cutout=insets.getDisplayCutout();if(cutout!=null)view.setPadding(cutout.getSafeInsetLeft(),cutout.getSafeInsetTop(),cutout.getSafeInsetRight(),cutout.getSafeInsetBottom());return insets;});overlay.requestApplyInsets();
        pauseBtn=button("Ⅱ",()->pauseGame());pauseBtn.setContentDescription(L("pause.open"));FrameLayout.LayoutParams p=new FrameLayout.LayoutParams(dp(62),dp(46),Gravity.TOP|Gravity.LEFT);p.setMargins(dp(14),dp(9),0,0);overlay.addView(pauseBtn,p);
        LinearLayout top=column();top.setPadding(dp(6),dp(4),dp(6),dp(4));top.setBackground(bg(0xD90C1421,13));hud=text("",15,GOLD,true);hint=text("",12,WHITE,false);hint.setMaxLines(2);append(top,hud);append(top,hint);FrameLayout.LayoutParams hp=new FrameLayout.LayoutParams(Math.min(getResources().getDisplayMetrics().widthPixels-dp(160),dp(530)),-2,Gravity.TOP|Gravity.CENTER_HORIZONTAL);hp.topMargin=dp(7);overlay.addView(top,hp);
        controls=new FrameLayout(this);overlay.addView(controls,new FrameLayout.LayoutParams(-1,-1));
        LinearLayout left=new LinearLayout(this);left.addView(control("←",L("control.left"),LEFT));left.addView(control("→",L("control.right"),RIGHT));FrameLayout.LayoutParams lp=new FrameLayout.LayoutParams(-2,-2,Gravity.BOTTOM|Gravity.LEFT);lp.setMargins(dp(12),0,0,dp(10));controls.addView(left,lp);
        LinearLayout right=new LinearLayout(this);swapButton=control("↔",L("story.room.relay.swap"),SWAP);fireButton=control("🔥",L("story.combat.fire"),FIRE);interactButton=control("⚙",L("control.repair"),INTERACT);interactButton.setTextSize(11);skillButton=control("↓ / ✦",L("endless.skill"),INTERACT);Button jump=control("↑",L("control.jump"),JUMP);right.addView(swapButton);right.addView(fireButton);right.addView(interactButton);right.addView(skillButton);right.addView(jump);FrameLayout.LayoutParams rp=new FrameLayout.LayoutParams(-2,-2,Gravity.BOTTOM|Gravity.RIGHT);rp.setMargins(0,0,dp(12),dp(10));controls.addView(right,rp);
        updateGame(snapshot);
    }
    Button control(String title,String desc,int mask){Button b=button(title,()->{});b.setContentDescription(desc);b.setTextSize(17);LinearLayout.LayoutParams p=new LinearLayout.LayoutParams(dp(62),dp(56));p.setMargins(dp(4),0,dp(4),0);b.setLayoutParams(p);b.setOnTouchListener((v,e)->{
        switch(e.getActionMasked()){
        case MotionEvent.ACTION_DOWN:if((held&mask)==0)taps.getAndUpdate(value->value|mask);held|=mask;b.setAlpha(.7f);return true;
        case MotionEvent.ACTION_UP:case MotionEvent.ACTION_CANCEL:held&=~mask;b.setAlpha(1);v.performClick();return true;
        default:return true;
        }
    });return b;}
    void startCommand(String command){held=0;taps.set(0);snapshot=command(command,"",0);renderedPhase="";clearPanel();updateGame(snapshot);audio.refresh();}
    void textIfChanged(TextView view,String value){if(!value.contentEquals(view.getText()))view.setText(value);}
    void updateGame(JSONObject s){
        if(s==null || !inGame)return;world.requestFrame(s);
        String mode=s.optString("mode"),phase=s.optString("phase");
        boolean endless=mode.equals("endless");boolean active=endless?phase.equals("running"):!(phase.equals("intro")||phase.equals("lost")||phase.equals("finished"));
        JSONArray events=s.optJSONArray("events");if(events!=null && s.optInt("serial")!=world.eventSeen){world.eventSeen=s.optInt("serial");for(int i=0;i<events.length();i++){String ev=events.optString(i);audio.cue(ev);world.feedback(ev,s);}}
        textIfChanged(hud,endless?F("endless.points",s.optInt("points"))+"  ·  "+repeat("♥",s.optInt("hearts"))+"  ◆"+s.optInt("energy")+"/8  ×"+s.optInt("multiplier"):
            F("story.room.number",s.optInt("room"),s.optInt("roomCount"))+" · "+repeat("♥",s.optInt("hearts"))+" · ◆"+s.optInt("buttons")+"/"+s.optInt("totalButtons")+" · "+F("story.combat.ammo",s.optInt("ammo"),4)+" · "+(int)s.optDouble("time")+"s");
        textIfChanged(hint,endless?(s.optDouble("distance")>0?F("endless.distance.v2",(int)(s.optDouble("distance")/100)):L("mode.endless")):L(s.optString("hint")));
        controls.setVisibility(active && !paused?View.VISIBLE:View.GONE);
        View left=controls.getChildAt(0);left.setVisibility(endless?View.GONE:View.VISIBLE);
        swapButton.setVisibility(!endless&&s.optBoolean("swap")?View.VISIBLE:View.GONE);fireButton.setVisibility(!endless&&s.optBoolean("fireVisible")?View.VISIBLE:View.GONE);fireButton.setEnabled(s.optInt("ammo")>0&&s.optString("hero").equals("rex"));fireButton.setAlpha(fireButton.isEnabled()?1:.38f);interactButton.setVisibility(!endless&&s.optBoolean("interactVisible")?View.VISIBLE:View.GONE);
        textIfChanged(interactButton,L(s.optString("interaction")));skillButton.setVisibility(endless?View.VISIBLE:View.GONE);skillButton.setAlpha(s.optBoolean("skill")?1f:.5f);
        if(!phase.equals(renderedPhase)||s.optInt("room",-1)!=renderedRoom||!renderedMode.equals(mode)){
            renderedPhase=phase;renderedRoom=s.optInt("room",-1);renderedMode=mode;
            if(!paused){clearPanel();
                if(endless && phase.equals("ready")) modal(L("mode.endless"),L("endless.tip")+"\n"+F("endless.best",s.optInt("best"))+"\n"+date(s),L("endless.start"),()->startCommand("begin"),L("pause.exit"),()->leave());
                if(endless && phase.equals("finished")) modal(L("endless.finish"),F("endless.summary.v2",s.optInt("cleared"),s.optInt("bestCombo"),s.optInt("pickups"))+"\n"+F("endless.best",s.optInt("best"))+"\n"+date(s),L("lost.retry"),()->startCommand("retry"),L("pause.exit"),()->leave());
                if(!endless && phase.equals("intro")){String stageName=L(s.optString("stageKey"));String body=s.optInt("room")==1?L(s.optString("stageKey")+".intro"):L(s.optString("intro"));if(s.optBoolean("rescue") && stageIndex==29)body=L("story.final.rescue.body");
                    boolean resumed=s.optBoolean("resumeExhausted")||!s.optString("resumeReason").isEmpty();
                    if(resumed){stageName=L("story.route.checkpoint");body=(s.optString("resumeReason").isEmpty()?"":L(s.optString("resumeReason"))+"\n")+(s.optBoolean("resumeExhausted")?L("story.hearts.exhausted"):F("story.hearts.retry",s.optInt("hearts")))+"\n"+F("story.route.resumeRoom",s.optInt("room"),s.optInt("roomCount"));}
                    modal(stageName,body+"\n"+L(s.optString("hint")),L(resumed||s.optInt("room")!=1?"story.room.continue":"intro.start"),()->startCommand("begin"),L("pause.exit"),()->leave());}
                if(!endless && phase.equals("lost"))modal(L("lost.title"),L(s.optString("loss"))+"\n"+(s.optInt("hearts")==0?L("story.hearts.exhausted"):F("story.hearts.retry",s.optInt("hearts"))),L("lost.retry"),()->startCommand("retry"),L("pause.exit"),()->leave());
            }
            audio.refresh();
        }
        if(!paused&&!endless&&phase.equals("finished")&&s.has("stars")&&s.optDouble("arrival")==0&&panel==null){
            int stars=s.optInt("stars");String body=(stars>0?F("story.score.stars",stars):L("story.score.notPassed"))+"\n"+F("story.score.metrics",s.optInt("buttons"),s.optInt("totalButtons"),(int)s.optDouble("time")+"s")+"\n"+(stars>0?L(s.optString("ending")):F("story.score.minimum",s.optInt("minButtons")));
            modal(L(stars>0?"story.cleared":"story.score.notPassed"),body,stars>0&&stageIndex<29?L("story.next"):L("finished.replay"),()->{if(stars>0&&stageIndex<29)startStory(stageIndex+1,false);else startCommand("restart");},L("pause.exit"),()->leave());
        }
    }
    void modal(String title,String body,String action,Runnable primary,String secondary,Runnable other){
        clearPanel();panel=column();panel.setBackground(bg(INK,20));panel.setGravity(Gravity.CENTER);append(panel,text(title,22,WHITE,true));append(panel,text(body,14,WHITE,false));append(panel,button(action,primary));if(secondary!=null)append(panel,button(secondary,other)); FrameLayout.LayoutParams lp=new FrameLayout.LayoutParams(Math.min(root.getWidth()>0?root.getWidth()-dp(48):getResources().getDisplayMetrics().widthPixels-dp(48),dp(520)),-2,Gravity.CENTER);overlay.addView(panel,lp);
    }
    void clearPanel(){if(panel!=null){if(panel.getParent()!=null)((android.view.ViewGroup)panel.getParent()).removeView(panel);panel=null;}}
    void pauseGame(){if(!inGame||paused)return;paused=true;if(world!=null)world.rendererTiming.flush();held=0;taps.set(0);command("clearInput","",0);command("checkpoint","",0);controls.setVisibility(View.GONE);audio.stopMusic();modal(L("pause.title"),"",L("pause.resume"),()->resumeGame(),L("pause.exit"),()->leave());
        append(panel,button(L("pause.restart"),()->new AlertDialog.Builder(this).setMessage(L("pause.confirm")).setPositiveButton(L("pause.restart"),(d,w)->{paused=false;startCommand("restart");}).setNegativeButton(L("pause.cancel"),null).show()));
        append(panel,button(L("audio.title"),()->soundDialog()));}
    void resumeGame(){paused=false;clearPanel();renderedPhase="";updateGame(snapshot);audio.refresh();}
    void leave(){inGame=false;command("leave","",0);clearPanel();showMenu();}
    int code(KeyEvent e){switch(e.getKeyCode()){case KeyEvent.KEYCODE_DPAD_LEFT:case KeyEvent.KEYCODE_A:return LEFT;case KeyEvent.KEYCODE_DPAD_RIGHT:case KeyEvent.KEYCODE_D:return RIGHT;case KeyEvent.KEYCODE_SPACE:case KeyEvent.KEYCODE_DPAD_UP:case KeyEvent.KEYCODE_BUTTON_A:return JUMP;case KeyEvent.KEYCODE_E:case KeyEvent.KEYCODE_BUTTON_B:case KeyEvent.KEYCODE_DPAD_DOWN:return INTERACT;case KeyEvent.KEYCODE_F:case KeyEvent.KEYCODE_BUTTON_X:return FIRE;case KeyEvent.KEYCODE_TAB:case KeyEvent.KEYCODE_BUTTON_Y:return SWAP;default:return 0;}}
    @Override public boolean dispatchKeyEvent(KeyEvent e){if(inGame){if(e.getKeyCode()==KeyEvent.KEYCODE_BUTTON_START||e.getKeyCode()==KeyEvent.KEYCODE_ESCAPE){if(e.getAction()==0){if(paused)resumeGame();else pauseGame();}return true;}int mask=code(e);if(mask!=0){if(e.getAction()==0&&!paused){String phase=snapshot.optString("phase");if(mask==JUMP && (phase.equals("intro")||phase.equals("ready"))){if(e.getRepeatCount()==0)startCommand("begin");return true;}if(mask==JUMP&&phase.equals("lost")){if(e.getRepeatCount()==0)startCommand("retry");return true;}if((held&mask)==0)taps.getAndUpdate(value->value|mask);held|=mask;}else held&=~mask;return true;}}return super.dispatchKeyEvent(e);}
    final class Audio{
        SoundPool pool; final Map<String,Integer> ids=new HashMap<>(); final Set<Integer> loaded=new HashSet<>();MediaPlayer music;String track="";final Map<String,Long> last=new HashMap<>();
        Audio(){pool=new SoundPool.Builder().setMaxStreams(5).setAudioAttributes(new AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_GAME).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()).build();
            pool.setOnLoadCompleteListener((p,id,status)->{if(status==0){loaded.add(id);if(screen.equals("splash")&&id==ids.getOrDefault("startup",-1))cue("startup");}});
            for(String cue:new String[]{"startup","jump","pickup","charge","fire","completed","finished","land","stomp","damage","death","respawn","shieldHit","upgrade","recharge","swap","combo","glide","roll"})try(AssetFileDescriptor afd=getAssets().openFd("audio/"+cue+".wav")){ids.put(cue,pool.load(afd,1));}catch(IOException ex){android.util.Log.e("RexAudio","Missing "+cue,ex);}
        }
        void cue(String cue){if(!foreground||!prefs.getBoolean("effects",true))return;if(cue.equals("crystal"))cue="pickup";if(cue.equals("chain"))cue="combo";if(cue.equals("shieldSpent"))cue="shieldHit";if(cue.equals("heart")||cue.equals("shield"))cue="upgrade";
            int id=ids.getOrDefault(cue,0);if(!loaded.contains(id))return;long now=SystemClock.uptimeMillis();if(now-last.getOrDefault(cue,0L)<140)return;last.put(cue,now);pool.play(id,.8f,.8f,1,0,1);}
        void refresh(){if(!foreground||!prefs.getBoolean("music",true)||paused||screen.equals("splash")){stopMusic();return;}String wanted=inGame?"gameplay":"menu";if(!wanted.equals(track)){stopMusic();try(AssetFileDescriptor fd=getAssets().openFd("audio/"+wanted+".wav")){music=new MediaPlayer();music.setAudioAttributes(new AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_GAME).setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build());music.setDataSource(fd.getFileDescriptor(),fd.getStartOffset(),fd.getLength());music.setLooping(true);music.setVolume(.37f,.37f);music.prepare();track=wanted;music.start();}catch(IOException ex){android.util.Log.e("RexAudio","Missing "+wanted,ex);}}else if(music!=null&&!music.isPlaying())music.start();}
        void stopMusic(){if(music!=null){music.release();music=null;}track="";}
        void stop(){stopMusic();pool.autoPause();}
        void close(){stopMusic();pool.release();}
    }
    final class GameView extends SurfaceView implements SurfaceHolder.Callback {
        JSONObject state; volatile JSONObject requestedState; Canvas c;Paint paint=new Paint(Paint.ANTI_ALIAS_FLAG);float scale,offset,floor,W,H;long visual=0;volatile long eventUntil=0;int eventSeen=-1;volatile String feedback="";volatile float flashX,flashY;volatile JSONArray displayedShot;boolean endless=false;
        final Typeface labelFont=Typeface.create("sans-serif-medium",Typeface.BOLD);
        final RectF drawingRect=new RectF();
        final Timing rendererTiming=new Timing("world surface render/post");
        final AtomicBoolean renderQueued=new AtomicBoolean();
        volatile boolean surfaceReady=false;
        HandlerThread renderThread;
        volatile Handler renderHandler;
        GameView(Context context){super(context);setFocusable(true);getHolder().addCallback(this);}
        @Override protected void onSizeChanged(int w,int h,int ow,int oh){
            super.onSizeChanged(w,h,ow,oh);
            if(w<=0||h<=0)return;
            // Source backdrops are 1280px wide: bound world buffer pixel cost
            // while leaving Android overlays and hit targets at full resolution.
            double scale=Math.min(1.0,1280.0/Math.max(w,h));
            getHolder().setFixedSize(Math.max(2,(int)Math.round(w*scale)),Math.max(2,(int)Math.round(h*scale)));
        }
        @Override public void surfaceCreated(SurfaceHolder holder){
            renderThread=new HandlerThread("RexCanvas",android.os.Process.THREAD_PRIORITY_DISPLAY);renderThread.start();
            renderHandler=new Handler(renderThread.getLooper());surfaceReady=true;requestFrame(requestedState);
        }
        @Override public void surfaceChanged(SurfaceHolder holder,int format,int width,int height){android.util.Log.i("RexPerf","World surface buffer "+width+"x"+height+"; Android views "+getWidth()+"x"+getHeight());requestFrame(requestedState);}
        @Override public void surfaceDestroyed(SurfaceHolder holder){
            surfaceReady=false;Handler h=renderHandler;renderHandler=null;
            if(h!=null)h.removeCallbacksAndMessages(null);
            if(renderThread!=null){renderThread.quitSafely();try{renderThread.join(250);}catch(InterruptedException e){Thread.currentThread().interrupt();}}
            renderQueued.set(false);rendererTiming.flush();
        }
        boolean acceptsSnapshot(){return !renderQueued.get();}
        void requestFrame(JSONObject next){
            if(next==null)return;requestedState=next;
            Handler h=renderHandler;
            if(surfaceReady&&h!=null&&renderQueued.compareAndSet(false,true))h.post(renderFrame);
        }
        final Runnable renderFrame=new Runnable(){
            public void run(){
                JSONObject next=requestedState;Canvas canvas=null;long start=System.nanoTime();
                try{
                    if(!surfaceReady||next==null)return;
                    state=next;
                    try{canvas=getHolder().lockHardwareCanvas();}catch(IllegalArgumentException|IllegalStateException unavailable){canvas=getHolder().lockCanvas();}
                    if(canvas!=null){drawScene(canvas);getHolder().unlockCanvasAndPost(canvas);canvas=null;if(active(next)&&!paused)rendererTiming.record(System.nanoTime()-start,start);else rendererTiming.flush();}
                }catch(IllegalArgumentException|IllegalStateException gone){android.util.Log.d("RexPerf","Surface changed during draw",gone);}
                finally{
                    if(canvas!=null)try{getHolder().unlockCanvasAndPost(canvas);}catch(Exception ignored){}
                    renderQueued.set(false);
                    if(surfaceReady&&requestedState!=next)requestFrame(requestedState);
                }
            }
        };
        void feedback(String event,JSONObject s){if(event.equals("death")||event.equals("respawn")||event.equals("damage")||event.equals("fire")||event.equals("finished")||event.equals("completed")){feedback=event;eventUntil=SystemClock.uptimeMillis()+420;if(event.equals("fire"))displayedShot=s.optJSONArray("shot");JSONArray p=s.optJSONArray("impact");if(p==null||p.length()<2)p=s.optJSONArray("pos");flashX=(float)px(p,0);flashY=(float)px(p,1);}}
        double px(JSONArray p,int i){return p==null?0:p.optDouble(i,0);}
        float x(double x){return (float)(x-offset)*scale;}
        float y(double y){return floor-(float)y*scale;}
        void fill(int color){paint.setColor(color);paint.setStyle(Paint.Style.FILL);}
        void box(float l,float t,float r,float b,int color,float round){fill(color);c.drawRoundRect(l,t,r,b,round,round,paint);}
        void rect(double a,double b,double d,double e,int col){fill(col);c.drawRect(x(a),y(e),x(d),y(b),paint);}
        void circle(double a,double b,float radius,int col){fill(col);c.drawCircle(x(a),y(b),radius*scale,paint);}
        void label(String text,float x,float y,float size,int col){fill(col);paint.setTextAlign(Paint.Align.CENTER);paint.setTypeface(labelFont);paint.setTextSize(size);c.drawText(text,x,y,paint);}
        void diamond(JSONArray p,int col){if(p==null)return;float xx=x(px(p,0)),yy=y(px(p,1));float r=9*scale;Path q=new Path();q.moveTo(xx,yy-r);q.lineTo(xx+r,yy);q.lineTo(xx,yy+r);q.lineTo(xx-r,yy);q.close();fill(col);c.drawPath(q,paint);paint.setStyle(Paint.Style.STROKE);paint.setStrokeWidth(2*scale);paint.setColor(GOLD);c.drawPath(q,paint);paint.setStyle(Paint.Style.FILL);}
        void storyButton(JSONArray p){if(p==null)return;double a=px(p,0),b=px(p,1);circle(a,b,13,0xFFF3C774);circle(a-4,b-4,1.8f,0xFF9C653B);circle(a+4,b-4,1.8f,0xFF9C653B);circle(a-4,b+4,1.8f,0xFF9C653B);circle(a+4,b+4,1.8f,0xFF9C653B);}
        void hero(String who,double a,double b,boolean ground,boolean running,double facing,float alpha){String file=who+(ground?(running?((visual/100)%2==0?"-run-a":"-run-b"):""):"-jump")+".png";Bitmap bm=bitmap(file);float xx=x(a),yy=y(b),size=88*scale;c.save();c.translate(xx,yy);c.scale((float)Math.signum(facing==0?1:facing),1);paint.setAlpha((int)(alpha*255));drawingRect.set(-size/2,-size*.78f,size/2,size*.22f);c.drawBitmap(bm,null,drawingRect,paint);paint.setAlpha(255);c.restore();}
        void sprite(String file,float l,float t,float r,float b){paint.setAlpha(255);drawingRect.set(l,t,r,b);c.drawBitmap(bitmap(file),null,drawingRect,paint);}
        void terrain(JSONArray p,boolean moving){double a=px(p,0),b=px(p,1),h=px(p,2);if(x(b)<0||x(a)>W)return;
            int zone=endless?state.optInt("zone")+1:state.optInt("world");
            int ground=zone==2?0xFF5A536D:zone==3?0xFF655047:0xFF614451;
            int ledge=zone==2?0xFF79709A:zone==3?0xFF846144:0xFF996044;
            int trim=zone==2?0xFFD8ADC3:zone==3?0xFFE2B86B:0xFFE9AA6D;
            if(!moving&&h==30)for(double t=a+14;t<b;t+=27)rect(t-2.5,h-2,t+2.5,h+10,0xFFB88365);
            float height=moving?18:46;box(x(a),y(h),x(b),y(h-height),h>30?ledge:ground,7*scale);box(x(a),y(h),x(b),y(h-(moving?6:8)),moving?0xFFA9D0C4:trim,4*scale);
            if(moving)label("↔",(x(a)+x(b))/2,y(h-12),17*scale,GOLD);
        }
        JSONArray arr(String key){JSONArray a=state.optJSONArray(key);return a==null?new JSONArray():a;}
        void array(String key,java.util.function.Consumer<JSONArray> f){JSONArray a=arr(key);for(int i=0;i<a.length();i++){JSONArray p=a.optJSONArray(i);if(p!=null)f.accept(p);}}
        void marker(JSONArray p,String glyph,int color){if(p==null||p.length()<2)return;circle(px(p,0),px(p,1)+18,15,color);label(glyph,x(px(p,0)),y(px(p,1)+18)+6*scale,20*scale,WHITE);}
        String worldArt(int n){return n==1?"toy-room.jpg":n==2?"pillow-forest.jpg":"night-station.jpg";}
        void drawScene(Canvas canvas){
            if(state==null)return;c=canvas;W=canvas.getWidth();H=canvas.getHeight();visual=SystemClock.uptimeMillis();scale=Math.min(H/425f,W/560f);
            JSONArray pos=state.optJSONArray("pos");double sx=px(pos,0),sy=px(pos,1);endless=state.optString("mode").equals("endless");
            int zone=endless?state.optInt("zone")+1:state.optInt("world",1);Bitmap b=bitmap(worldArt(zone));float factor=Math.max(W*1.19f/b.getWidth(),H/b.getHeight()),bw=b.getWidth()*factor,bh=b.getHeight()*factor;float sway=(float)Math.sin(sx/1750)*W*.085f;sprite(worldArt(zone),(W-bw)/2+sway,(H-bh)/2,(W+bw)/2+sway,(H+bh)/2);
            fill(0x66263550);c.drawRect(0,0,W,H,paint);float viewW=W/scale;
            offset=endless?(float)Math.max(0,sx-viewW*.30):Math.max(0,Math.min((float)state.optDouble("far",2400)+90-viewW,(float)sx-viewW*.34f));floor=H*.74f+(endless?0:Math.max(0,(float)sy-168)*scale);
            fill(0xFF111E2D);c.drawRect(0,H*.87f,W,H,paint);
            if(endless){
                JSONArray segments=arr("segments");for(int i=0;i<segments.length();i++){JSONObject s=segments.optJSONObject(i);if(s==null)continue;double start=s.optDouble("x0"),land=s.optDouble("landing");terrain(new JSONArray(Arrays.asList(start,land,30)),false);
                    if(!s.optBoolean("picked"))diamond(s.optJSONArray("bonus"),0xFFDEB15D);
                    JSONObject h=s.optJSONObject("hazard");if(h!=null){double hx=h.optDouble("x"),hw=h.optDouble("width"),hh=h.optDouble("height");String kind=h.optString("kind");boolean beam=kind.equals("lowBeam")||kind.equals("sweeper");double low=beam?30+hh-19:30;rect(hx-hw/2,low,hx+hw/2,30+hh,0xFFC47763);label(beam?"↓":"↑",x(hx),y(30+hh+18),20*scale,GOLD);}
                }
            }else{
                array("terrain",p->terrain(p,false));array("ferryRails",p->{double railStart=px(p,0),railEnd=px(p,1),h=px(p,2),travel=px(p,3);rect(railStart-travel,h-15,railEnd+travel,h-12,0xFFB3CED8);});array("moving",p->terrain(p,true));
                if(state.optBoolean("bridgeOpen"))terrain(state.optJSONArray("bridge"),true);
                if(state.optBoolean("bridgeRoom")){
                    String phase=state.optString("phase");if(phase.equals("findButton")) marker(state.optJSONArray("button"),"◆",0xFF9D764A);if(phase.equals("findPlank"))marker(state.optJSONArray("plank"),"▰",0xFF8E653F);if(phase.equals("repairBridge"))marker(state.optJSONArray("repair"),"⚙",0xFF467E88);
                    JSONArray motor=state.optJSONArray("motor");if(motor!=null&&motor.length()==2){double mx=px(motor,0),my=px(motor,1);rect(0,my-12,state.optDouble("far"),my-5,0xFF6F7281);rect(mx-90,my,mx,my+38,0xFF7B4B43);circle(mx-20,my,9,0xFF252A35);circle(mx-65,my,9,0xFF252A35);if(state.optBoolean("chase"))rect(state.optDouble("collapse")-12,my,state.optDouble("collapse")+3,200,0x70FA7056);}
                }
                array("bonus",p->storyButton(p));array("cells",p->marker(p,"🔥",0xFFBD6954));
                JSONArray sentry=arr("sentry");for(int i=0;i<sentry.length();i++){JSONObject s=sentry.optJSONObject(i);String sig=s.optString("signal");int co=sig.equals("danger")?0x88E65E52:sig.equals("warning")?0x77DEB34A:0x4459BC8A;
                    rect(s.optDouble("start"),30,s.optDouble("end"),s.optDouble("height"),co);label(sig.equals("safe")?"→":sig.equals("warning")?"!":"×",x((s.optDouble("start")+s.optDouble("end"))/2),y(s.optDouble("height")+15),21*scale,GOLD);}
                JSONArray relay=arr("relay"),targets=arr("targets");int done=state.optInt("targetDone");JSONArray cargoDone=arr("cargoCompleted");for(int i=0;i<targets.length();i++){JSONArray p=targets.optJSONArray(i);JSONObject rel=relay.optJSONObject(i);boolean completed=i<done||cargoDone.toString().matches(".*\\b"+i+"\\b.*");String glyph=completed?"✓":rel!=null?(rel.optBoolean("fire")?"🔥":rel.optString("hero").equals("teddy")?"T":"R"):""+(i+1);marker(p,glyph,completed?0xFF4F9A75:0xFF556784);}
                if(state.optBoolean("guardian")&&sentry.length()>0){JSONObject zoneObj=sentry.optJSONObject(Math.min(done,sentry.length()-1));double gx=(zoneObj.optDouble("start")+zoneObj.optDouble("end"))/2, gy=218+Math.sin(state.optDouble("elapsed")*2.2)*7;circle(gx,gy,27,0xFF67738C);circle(gx,gy,16,0xFF25364A);circle(gx,gy,9,zoneObj.optString("signal").equals("danger")?0xFFFF9D8A:0xFFF6D48C);}
                JSONArray cargo=arr("cargo");for(int i=0;i<cargo.length();i++){JSONArray p=cargo.optJSONArray(i);double a=px(p,0),b0=px(p,1);rect(a-17,b0,a+17,b0+35,0xFFAF7B50);label(String.valueOf(i+1),x(a),y(b0+10),18*scale,GOLD);}
                JSONArray enemies=arr("enemies");for(int i=0;i<enemies.length();i++){JSONObject e=enemies.optJSONObject(i);JSONArray p=e.optJSONArray("p");double a=px(p,0),b0=px(p,1);rect(a-15,b0,a+15,b0+34,e.optBoolean("warning")?0xFFE8C679:0xFF976359);label("⚙",x(a),y(b0+9),18*scale,WHITE);}
                JSONArray props=arr("props");for(int i=0;i<props.length();i++){JSONObject p=props.optJSONObject(i);JSONArray pt=p.optJSONArray("p");if(p.optString("kind").equals("lamp"))marker(pt,p.optBoolean("lit")?"✓":"◈",p.optBoolean("lit")?0xFFB5A84B:0xFF657D9A);else{double a=px(pt,0),b0=px(pt,1);rect(a-19,b0-18,a+19,b0+18,0xFFB78D64);label("▦",x(a),y(b0-5),20*scale,GOLD);}}
                JSONArray drops=arr("drops");for(int i=0;i<drops.length();i++){JSONObject q=drops.optJSONObject(i);marker(q.optJSONArray("p"),q.optString("kind").equals("ember")?"🔥":q.optString("kind").equals("shield")?"⬡":"↟",0xFF459596);}
                JSONArray refill=arr("refill");if(refill.length()==2){marker(refill,"🔥",0xFFA1784C);float progress=(float)state.optDouble("refillProgress");rect(px(refill,0)-18,px(refill,1)-8,px(refill,0)-18+36*Math.min(1,progress/1.4),px(refill,1)-3,0xFFFECA6E);}
                JSONArray start=state.optJSONArray("spawn"),end=state.optJSONArray("end");double ex=px(end,0),ey=px(end,1);rect(ex-20,ey,ex+20,ey+64,state.optBoolean("exitReady")?0xFF45836F:0xFF6B6C8B);rect(ex-14,ey+5,ex+14,ey+58,0xFF25364A);
                label(state.optBoolean("exitReady")?"✓":"⌑",x(ex),y(ey+29),22*scale,GOLD);label(L("story.route.exit"),x(ex),y(ey+79),13*scale,WHITE);rect(px(start,0)-26,px(start,1),px(start,0)+26,px(start,1)+67,0xFF315B58);rect(px(start,0)-18,px(start,1)+10,px(start,0)+18,px(start,1)+58,0xFF213948);
                label(L("story.route.start"),x(px(start,0)),y(px(start,1)+84),13*scale,WHITE);
                if(state.optBoolean("rescue"))hero("teddy",ex+28,ey,true,false,1,1);
                JSONArray guide=state.optJSONArray("guide");
                if(guide!=null&&!state.optString("phase").equals("lost")&&!state.optString("phase").equals("finished")){
                    double gx=px(guide,0),gy=Math.max(100,Math.min(px(guide,1)+92,sy+155));
                    String glyph=state.optString("guideGlyph");
                    if(gx<offset+35){gx=offset+35;glyph="←";}
                    if(gx>offset+viewW-35){gx=offset+viewW-35;glyph="→";}
                    circle(gx,gy,24,0xFFFFE19A);circle(gx,gy,21,0xFF172C40);label(glyph,x(gx),y(gy)+7*scale,24*scale,GOLD);
                }
            }
            boolean alive=!state.optString("phase").equals("lost")&&!state.optString("phase").equals("finished");
            float opacity=1;
            if(visual<eventUntil && feedback.equals("death"))opacity=.35f+.65f*(eventUntil-visual)/420f;
            if(visual<eventUntil && feedback.equals("respawn"))opacity=1-.6f*(eventUntil-visual)/420f;
            if(state.optBoolean("shield"))circle(sx,sy+30,34,0x3341D7DA);
            hero(state.optString("hero","rex"),sx,sy,state.optBoolean("grounded"),alive&&(endless||held!=0||state.optBoolean("chase")),state.optDouble("facing",1),opacity);
            if(visual<eventUntil){float remaining=(eventUntil-visual)/420f;if(feedback.equals("fire")){JSONArray shot=displayedShot;if(shot!=null&&shot.length()==2){JSONArray origin=shot.optJSONArray(0),tip=shot.optJSONArray(1);fill(0xFFFDD36B);paint.setStrokeWidth(8*scale);c.drawLine(x(px(origin,0)),y(px(origin,1)),x(px(tip,0)),y(px(tip,1)),paint);}}
                else{circle(flashX,flashY+25,(1-remaining)*40+10,feedback.equals("death")||feedback.equals("damage")?0x80DE7056:0x808DE0B8);label(feedback.equals("death")?"!":feedback.equals("respawn")?"↟":"✓",x(flashX),y(flashY+85),23*scale,GOLD);}}
        }
    }
}
