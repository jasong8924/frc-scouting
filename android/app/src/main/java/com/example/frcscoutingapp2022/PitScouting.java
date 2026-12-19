package com.example.frcscoutingapp2022;

import androidx.appcompat.app.AppCompatActivity;
import androidx.core.app.ActivityCompat;

import android.Manifest;
import android.annotation.SuppressLint;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.graphics.Bitmap;
import android.os.Build;
import android.os.Bundle;
import android.view.View;
import android.widget.CheckBox;
import android.widget.EditText;
import android.widget.ImageView;
import android.widget.Toast;

import com.google.zxing.BarcodeFormat;
import com.google.zxing.MultiFormatWriter;
import com.google.zxing.WriterException;
import com.google.zxing.common.BitMatrix;
import com.journeyapps.barcodescanner.BarcodeEncoder;

import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;

public class PitScouting extends AppCompatActivity implements View.OnClickListener {
    private String data = "";
    private Bitmap bitmap;

    //Varibles
    private static EditText TeamNumPit;
    private static EditText Weight;
    private static EditText Capacity;
    private static EditText MotorType;
    private static EditText DriveType;
    private static EditText robotLength;
    private static EditText RobotWidth;
    private static String locationClimb;
    private static EditText aimPos;
    private static EditText extra;
    private static EditText robotName;
    private static int AutoStartLeft;
    private static int AutoStartMid;
    private static int AutoStartRight;
    private static String route;
    private static int trench;
    private static int bump;
    //PitScouting varibles
    public static int L1;
    public static int L2;
    public static int L3;
    public static int autoClimb;
    public static String intakeMethod="";
    public static String locationScoringAlgae="";
    public static String abilityToMove ="";





    private static ImageView iv_output2;
    @SuppressLint("MissingInflatedId")
    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        setContentView(R.layout.activity_pit_scouting);



        findViewById(R.id.pitScoutingSave).setOnClickListener(this);
        findViewById(R.id.newActivityPitScouting).setOnClickListener(this);


        //initializing text varibles
        TeamNumPit = (EditText) findViewById(R.id.TeamNumPit);
        Weight = (EditText) findViewById(R.id.Weight);
        Capacity = (EditText) findViewById(R.id.Capacity);
        MotorType = (EditText) findViewById(R.id.MotorType);
        robotLength = (EditText) findViewById(R.id.robotLength);
        RobotWidth = (EditText) findViewById(R.id.RobotWidth);
        aimPos = (EditText) findViewById(R.id.aimPos);
        extra = (EditText) findViewById(R.id.extra);
        DriveType = (EditText) findViewById(R.id.DriveType);
        robotName = (EditText) findViewById(R.id.robotName);

        locationClimb = "";
        route = "" ;

        iv_output2 = findViewById(R.id.iv_output2);



    }

    @Override
    public void onClick(View view) {
        switch(view.getId()){

            case R.id.pitScoutingSave:
                // Rebuild these each press so pressing Save twice doesn't double them up
                locationClimb = "";
                route = "";
                if(L1==1) locationClimb +="L1-";
                if(L2==1) locationClimb +="L2-";
                if(L3==1) locationClimb +="L3-";
                if(autoClimb==1) locationClimb +="Auto CLimb";
                if(AutoStartLeft==1) route +="Left-";
                if(AutoStartMid==1) route +="Mid-";
                if(AutoStartRight==1) route +="Right-";

                if(!TeamNumPit.getText().toString().trim().matches("\\d+")) {
                    Toast.makeText(this, "Enter the team number", Toast.LENGTH_SHORT).show();
                    break;
                }
                // 14 fields, format "watchdawg-2026-pit". Text is cleaned so a comma can't shift fields.
                data = TeamNumPit.getText().toString().trim() + ","
                        + QrText.clean(Weight.getText().toString()) + ","
                        + QrText.clean(Capacity.getText().toString()) + ","
                        + QrText.clean(MotorType.getText().toString()) + ","
                        + QrText.clean(DriveType.getText().toString()) + ","
                        + QrText.clean(robotLength.getText().toString()) + ","
                        + QrText.clean(RobotWidth.getText().toString()) + ","
                        + locationClimb + "," + abilityToMove + "," + intakeMethod + ","
                        + QrText.clean(aimPos.getText().toString()) + ","
                        + route + ","
                        + QrText.clean(extra.getText().toString()) + ","
                        + QrText.clean(robotName.getText().toString());

                //Initialize multi format writer
                MultiFormatWriter writer = new MultiFormatWriter();
                try {
                    BitMatrix matrix = writer.encode(data, BarcodeFormat.QR_CODE, 600, 600);
                    BarcodeEncoder encoder = new BarcodeEncoder();
                    bitmap = encoder.createBitmap(matrix);
                    iv_output2.setImageBitmap(bitmap);

                    if (Build.VERSION.SDK_INT >= 23) {
                        if (checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE)
                            == PackageManager.PERMISSION_GRANTED){
                            saveImage(bitmap, TeamNumPit.getText().toString() + "pit_scouting.png");
                        }
                        else {
                            ActivityCompat.requestPermissions(PitScouting.this, new String[] {Manifest.permission.WRITE_EXTERNAL_STORAGE}, 1);
                        }
                    }


                } catch(WriterException e){
                    e.printStackTrace();
                }

                break;
            case R.id.newActivityPitScouting:
                L1=0;
                L2=0;
                L3=0;
                AutoStartLeft=0;
                AutoStartMid=0;
                AutoStartRight=0;
                autoClimb=0;
                intakeMethod="";
                locationClimb="";
                abilityToMove ="";
                route = "" ;
                startActivity(new Intent(this, HomeScreen.class));
                break;

        }
    }
    public void onCheckBoxClicked(View view) {
        // Is view checked
        boolean checked = ((CheckBox) view).isChecked();

        // Check which one clicked
        switch (view.getId()) {
            case R.id.trench:
                if(abilityToMove.equals("trench")){
                    abilityToMove = "";
                }
                else if(abilityToMove.equals("both")){
                    abilityToMove = "bump";
                }
                else {
                    if (abilityToMove.equals("bump"))
                        abilityToMove = "both";
                    else abilityToMove = "trench";
                }
                break;
            case R.id.bump:
                if(abilityToMove.equals("bump")){
                    abilityToMove = "";
                }
                else if(abilityToMove.equals("both")){
                    abilityToMove = "trench";
                }
                else {
                    if (abilityToMove.equals("trench"))
                        abilityToMove = "both";
                    else abilityToMove = "bump";
                }
                break;
            case R.id.ground:
                if(intakeMethod.equals("ground")){
                    intakeMethod = "";
                }
                else if(intakeMethod.equals("both")){
                    intakeMethod = "human player";
                }
                else {
                    if (intakeMethod.equals("human player"))
                        intakeMethod = "both";
                    else intakeMethod = "ground";
                }
                break;
            case R.id.HP:
                if(intakeMethod.equals("human player")){
                    intakeMethod = "";
                }
                else if(intakeMethod.equals("both")){
                    intakeMethod = "ground";
                }
                else {
                    if (intakeMethod.equals("ground"))
                        intakeMethod = "both";
                    else intakeMethod = "human player";
                }
                break;
            /* case R.id.barge:
                if(locationScoringAlgae.equals("barge")){
                    locationScoringAlgae = "";
                }
                else if(locationScoringAlgae.equals("both")){
                    locationScoringAlgae = "processor";
                }
                else {
                    if (locationScoringAlgae.equals("processor"))
                        locationScoringAlgae = "both";
                    else locationScoringAlgae = "barge";
                }
                break;
            case R.id.processor:
                if(locationScoringAlgae.equals("processor")){
                    locationScoringAlgae = "";
                }
                else if(locationScoringAlgae.equals("both")){
                    locationScoringAlgae = "barge";
                }
                else {
                    if (locationScoringAlgae.equals("barge"))
                        locationScoringAlgae = "both";
                    else locationScoringAlgae = "processor";
                }
                break; */
            case R.id.L1:
                if(L1==1) L1=0;
                else L1=1;
                break;
            case R.id.L2:
                if(L2==1) L2=0;
                else L2=1;
                break;
            case R.id.L3:
                if(L3==1) L3=0;
                else L3=1;
                break;
            case R.id.AutoStartLeft:
                if(AutoStartLeft==1) AutoStartLeft=0;
                else AutoStartLeft=1;
                break;
            case R.id.AutoStartMid:
                if(AutoStartMid==1) AutoStartMid=0;
                else AutoStartMid=1;
                break;
            case R.id.AutoStartRight:
                if(AutoStartRight==1) AutoStartRight=0;
                else AutoStartRight=1;
                break;
            case R.id.autoClimb:
                if(autoClimb==1) autoClimb=0;
                else autoClimb=1;
                break;
        }


    }

    private void saveImage(Bitmap bitmap, String name) {
        File mypath = new File("/storage/emulated/0/Download",name);

        FileOutputStream fos = null;
        try{
            fos = new FileOutputStream(mypath);
            bitmap.compress (Bitmap.CompressFormat.PNG, 100, fos);
            Toast.makeText(PitScouting.this, "QR Code saved", Toast.LENGTH_SHORT).show();
        }
        catch (Exception e){
            Toast.makeText(PitScouting.this, "Error saving QR Code to gallery", Toast.LENGTH_SHORT).show();
            e.printStackTrace();
        }
        finally {
            try{
                fos.flush();
                fos.close();
            }
            catch (IOException e){
                e.printStackTrace();
            }
        }

    }
}