package com.sanlibrk.rexandteddy;
import android.app.Instrumentation;
import android.app.Activity;
import android.os.Bundle;
import android.content.*;
import org.json.*;
import java.io.File;

/** Actual Android process / JNI tests, not a Java model of the game. */
public final class EngineInstrumentation extends Instrumentation {
    private int assertions;
    private String location;
    private JSONObject call(String cmd,int n){return MainActivity.invoke(cmd,"",n,0,0,0);}
    private JSONObject tick(int direction,int taps){return MainActivity.invoke("tick","",0,1.0/60,direction,taps);}
    private void check(boolean b,String name){assertions++;if(!b)throw new AssertionError(name);}
    private void advance(double target,int taps){JSONObject state=tick(2,taps);for(int i=0;i<800 && state.optJSONArray("pos").optDouble(0)<target && !state.optString("phase").equals("finished") && !state.optString("phase").equals("lost");i++)state=tick(2,0);}
    private void waitTicks(int n){for(int i=0;i<n;i++)tick(0,0);}
    @Override public void onCreate(Bundle arguments){super.onCreate(arguments);start();}
    @Override public void onStart(){
        Bundle output=new Bundle();
        try{
            File path=new File(getTargetContext().getCacheDir(),"engine-"+System.nanoTime());check(path.mkdirs(),"private test directory");
            location=path.getAbsolutePath();
            JSONObject menu=MainActivity.invoke("init",location,0,0,0,0);
            JSONArray levels=menu.getJSONArray("stages");check(levels.length()==30,"30 campaign stages");
            int rooms=0;for(int i=0;i<levels.length();i++)rooms+=levels.getJSONObject(i).getInt("rooms");check(rooms==96,"96 authored rooms");
            check(levels.getJSONObject(0).getBoolean("unlocked")&&!levels.getJSONObject(1).getBoolean("unlocked"),"initial chapter gating");
            JSONObject story=call("story",0);check(story.getString("phase").equals("intro")&&story.getInt("hearts")==3,"story opens with three hearts");
            check(!story.getBoolean("swap"),"first rescue Rex alone");
            check(call("begin",0).getString("phase").equals("findButton"),"authored opening");
            JSONObject baseline=null;
            for(int i=0;i<20;i++)baseline=tick(2,0);
            call("restart",0);call("begin",0);
            for(int i=0;i<20;i++)MainActivity.nativeStep(1.0/60,2,0);
            JSONObject split=MainActivity.decode(MainActivity.nativeSnapshot());
            check(Math.abs(split.getJSONArray("pos").getDouble(0)-baseline.getJSONArray("pos").getDouble(0))<1e-6,"step-only JNI position identical to original request path");
            check(Math.abs(split.getDouble("time")-baseline.getDouble("time"))<1e-6,"step-only fixed simulation time identical");
            call("restart",0);call("begin",0);
            advance(245,0);advance(354,4);waitTicks(50);advance(526,4);waitTicks(50);advance(822,0);
            check(tick(0,8).getString("phase").equals("escape"),"bridge repaired by real engine");
            waitTicks(230);JSONObject lost=tick(0,0);check(lost.getString("phase").equals("lost")&&lost.getInt("hearts")==2,"single life loss");
            check(call("retry",0).getString("phase").equals("findButton"),"checkpoint retry");
            check(call("checkpoint",0).getInt("hearts")==2,"life kept after retry");
            MainActivity.invoke("init",location,0,0,0,0);
            check(call("resume",0).getInt("hearts")==2,"life persists after native reinitialization");
            call("begin",0);
            advance(245,0);advance(354,4);waitTicks(50);advance(526,4);waitTicks(50);advance(822,0);tick(0,8);
            advance(1388,0);advance(1650,4);advance(1763,0);advance(2020,4);advance(2300,0);
            waitTicks(35);JSONObject next=tick(0,0);
            check(next.getInt("room")==2 && next.getInt("hearts")==2 && next.getString("phase").equals("intro"),"real rescue completed and next checkpoint protected");
            MainActivity.invoke("init",location,0,0,0,0);
            JSONObject resumed=call("resume",0);check(resumed.getInt("room")==2&&resumed.getInt("hearts")==2,"banked room and hearts survive app relaunch");
            call("restart",0);
            for(int expected=2;expected>=0;expected--){
                call("begin",0);
                advance(245,0);advance(354,4);waitTicks(50);advance(526,4);waitTicks(50);advance(822,0);tick(0,8);
                waitTicks(230);check(tick(0,0).getInt("hearts")==expected,"heart countdown");
                call("retry",0);
            }
            check(call("checkpoint",0).getInt("room")==1&&call("checkpoint",0).getInt("hearts")==3,"all three lives lost restarts whole chapter");
            JSONObject e=call("endless",0);check(e.getString("phase").equals("ready"),"endless readiness");
            call("begin",0);
            for(int i=0;i<1500;i++){e=tick(0,0);if(e.getString("phase").equals("finished"))break;}
            int points=e.getInt("best");double date=e.getDouble("date");
            check(points>0&&date>0,"live record and timestamp exist");
            check(e.getString("phase").equals("finished"),"endless final death");
            call("retry",0);check(tick(0,0).getInt("best")>=points,"retry preserves record");
            MainActivity.invoke("init",location,0,0,0,0);
            JSONObject stored=call("endless",0);check(stored.getInt("best")>=points&&stored.getDouble("date")>=date,"record persisted across process initialization");
            JSONObject teddy=call("endless",1);check(teddy.getString("hero").equals("teddy")&&teddy.getInt("best")==0,"separate hero records");
            output.putString("stream","\nRex Android JNI: "+assertions+" assertions passed\n");
            finish(Activity.RESULT_OK,output);
        }catch(Throwable error){output.putString("stream","\nFAILED: "+error+"\n");finish(Activity.RESULT_CANCELED,output);}
    }
}
