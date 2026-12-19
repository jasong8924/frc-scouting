package com.example.frcscoutingapp2022;

import android.app.Activity;
import android.content.Intent;
import android.graphics.Bitmap;
import android.net.Uri;
import android.os.Bundle;

import androidx.annotation.Nullable;
import androidx.fragment.app.Fragment;

import android.view.LayoutInflater;
import android.view.View;
import android.view.ViewGroup;
import android.widget.ImageView;
import android.widget.Toast;

import com.google.zxing.BarcodeFormat;
import com.google.zxing.MultiFormatWriter;
import com.google.zxing.WriterException;
import com.google.zxing.common.BitMatrix;
import com.journeyapps.barcodescanner.BarcodeEncoder;

import java.io.OutputStream;
import java.nio.charset.StandardCharsets;

public class save extends Fragment implements View.OnClickListener {

    public static Bitmap bitmap;
    public static final int CREATE_FILE = 1;

    /** The last line built, so the CSV file holds exactly what the QR code holds. */
    private String pendingCsv = "";

    private ImageView ivOutput;

    @Override
    public View onCreateView(LayoutInflater inflater, ViewGroup container,
                             Bundle savedInstanceState) {
        View view = inflater.inflate(R.layout.fragment_save, container, false);

        view.findViewById(R.id.generateQR).setOnClickListener(this);
        view.findViewById(R.id.newMatch2).setOnClickListener(this);
        view.findViewById(R.id.saveFile2).setOnClickListener(this);
        ivOutput = view.findViewById(R.id.iv_output);

        return view;
    }

    @Override
    public void onClick(View view) {
        MainActivity main = (MainActivity) getActivity();
        if (main == null) return;

        switch (view.getId()) {
            case R.id.generateQR: {
                String line = buildLine(main);
                if (line == null) return;  // a required field is missing; a message was shown
                try {
                    BitMatrix matrix = new MultiFormatWriter().encode(line, BarcodeFormat.QR_CODE, 600, 600);
                    bitmap = new BarcodeEncoder().createBitmap(matrix);
                    ivOutput.setImageBitmap(bitmap);
                } catch (WriterException e) {
                    e.printStackTrace();
                    toast("Couldn't make the QR code");
                }
                break;
            }

            case R.id.newMatch2:
                resetMatchData();
                startActivity(new Intent(getActivity(), HomeScreen.class));
                break;

            case R.id.saveFile2: {
                String line = buildLine(main);
                if (line == null) return;
                pendingCsv = line + "\n";

                Intent newIntent = new Intent(Intent.ACTION_CREATE_DOCUMENT);
                newIntent.addCategory(Intent.CATEGORY_OPENABLE);
                newIntent.setType("text/csv");
                newIntent.putExtra(Intent.EXTRA_TITLE,
                        "match" + MainActivity.matchNumber + "_team" + MainActivity.teamNumber + ".csv");
                startActivityForResult(newIntent, CREATE_FILE);
                break;
            }
        }
    }

    /** Writes the CSV once the user has picked where to save it. */
    @Override
    public void onActivityResult(int requestCode, int resultCode, @Nullable Intent result) {
        super.onActivityResult(requestCode, resultCode, result);
        if (requestCode != CREATE_FILE || resultCode != Activity.RESULT_OK
                || result == null || result.getData() == null) return;

        Uri uri = result.getData();
        try (OutputStream out = requireContext().getContentResolver().openOutputStream(uri)) {
            out.write(pendingCsv.getBytes(StandardCharsets.UTF_8));
            toast("Saved");
        } catch (Exception e) {
            e.printStackTrace();
            toast("Couldn't save the file");
        }
    }

    /**
     * Builds the 16-field line the Scan Station expects (format "watchdawg-2026").
     * Field order must not change without updating scan_fields in the database.
     * Returns null, after telling the scout, if team, match or alliance is missing.
     */
    private String buildLine(MainActivity main) {
        MainActivity.teamNumber = main.getTeamNumberText().trim();
        MainActivity.matchNumber = main.getMatchNumberText().trim();
        MainActivity.scoutName = main.getScoutNameText();
        MainActivity.TournamentName = main.getTournamentText();
        GlobalVariables.setTournamentNum(MainActivity.TournamentName);
        if (endgame.additionalNotesText != null) {
            endgame.additionalNotes = endgame.additionalNotesText.getText().toString();
        }

        if (!MainActivity.teamNumber.matches("\\d+")) { toast("Enter the team number"); return null; }
        if (!MainActivity.matchNumber.matches("\\d+")) { toast("Enter the match number"); return null; }
        if (MainActivity.alliance < 0) { toast("Pick Red or Blue on the Auto tab"); return null; }

        return MainActivity.teamNumber + "," + MainActivity.matchNumber + ","
                /* Auto */    + Auto.Climb + "," + Auto.AutoHub + ","
                /* Teleop */  + MainActivity.playedDefense + "," + MainActivity.defendedOn + ","
                              + MainActivity.passedFuel + "," + Teleop.TeleopHub + ","
                /* Endgame */ + endgame.L1 + "," + endgame.L2 + "," + endgame.L3 + ","
                /* Other */   + endgame.penalty + "," + endgame.deadBot + "," + MainActivity.alliance + ","
                              + QrText.clean(endgame.additionalNotes) + "," + QrText.clean(MainActivity.scoutName);
    }

    private void toast(String msg) {
        Toast.makeText(getContext(), msg, Toast.LENGTH_SHORT).show();
    }

    /** Clears everything from the last match so nothing carries over. */
    private void resetMatchData() {
        Auto.Climb = 0;
        Auto.AutoHub = 0;
        Teleop.TeleopHub = 0;
        MainActivity.playedDefense = 0;
        MainActivity.defendedOn = 0;
        MainActivity.passedFuel = 0;
        MainActivity.alliance = -1;
        endgame.L1 = 0;
        endgame.L2 = 0;
        endgame.L3 = 0;
        endgame.penalty = 0;
        endgame.deadBot = 0;
        endgame.additionalNotes = "";
        bitmap = null;
        pendingCsv = "";
    }
}
