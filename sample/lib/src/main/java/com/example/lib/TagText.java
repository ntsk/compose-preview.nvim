package com.example.lib;

public final class TagText {
    private TagText() {}

    public static String normalize(String text) {
        return text.trim().toLowerCase().replace(' ', '-');
    }
}
