package com.example.frcscoutingapp2022;

/** Helpers for building the comma-separated QR line the Scan Station reads. */
public final class QrText {
    private QrText() {}

    /**
     * Makes free text safe for the QR line: commas become semicolons (a comma would
     * shift every field after it), line breaks become spaces, and null becomes "".
     */
    public static String clean(String s) {
        if (s == null) return "";
        return s.replace(',', ';')
                .replace('\r', ' ')
                .replace('\n', ' ')
                .trim();
    }
}
