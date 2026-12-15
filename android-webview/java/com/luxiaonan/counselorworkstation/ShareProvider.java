package com.luxiaonan.counselorworkstation;

import android.content.ContentProvider;
import android.content.ContentValues;
import android.database.Cursor;
import android.net.Uri;
import android.os.ParcelFileDescriptor;

import java.io.File;
import java.io.FileNotFoundException;

/**
 * 只为「拍照上传」提供一个 content:// 出口：
 * 相机应用把照片写进本应用 cache 目录下的临时文件，WebView 再按 Uri 读取。
 * 不对外导出（exported=false），也不需要任何存储权限。
 */
public class ShareProvider extends ContentProvider {

    public static final String AUTHORITY = "com.luxiaonan.counselorworkstation.share";

    @Override
    public boolean onCreate() {
        return true;
    }

    @Override
    public ParcelFileDescriptor openFile(Uri uri, String mode) throws FileNotFoundException {
        File f = resolve(uri);
        File parent = f.getParentFile();
        if (parent != null && !parent.exists()) parent.mkdirs();
        return ParcelFileDescriptor.open(f, ParcelFileDescriptor.parseMode(mode));
    }

    private File resolve(Uri uri) throws FileNotFoundException {
        if (getContext() == null) throw new FileNotFoundException("no context");
        String name = uri.getLastPathSegment();
        if (name == null || name.isEmpty()) throw new FileNotFoundException("bad uri");
        name = name.replace('\\', '/');
        int k = name.lastIndexOf('/');
        if (k >= 0) name = name.substring(k + 1);
        if (name.isEmpty()) throw new FileNotFoundException("bad uri");
        File dir = new File(getContext().getCacheDir(), "capture");
        return new File(dir, name);
    }

    @Override
    public String getType(Uri uri) {
        String n = uri.getLastPathSegment();
        if (n != null && n.toLowerCase(java.util.Locale.ROOT).endsWith(".png")) return "image/png";
        return "image/jpeg";
    }

    @Override
    public Cursor query(Uri uri, String[] projection, String selection, String[] selectionArgs, String sortOrder) {
        return null;
    }

    @Override
    public Uri insert(Uri uri, ContentValues values) {
        return null;
    }

    @Override
    public int delete(Uri uri, String selection, String[] selectionArgs) {
        return 0;
    }

    @Override
    public int update(Uri uri, ContentValues values, String selection, String[] selectionArgs) {
        return 0;
    }
}
