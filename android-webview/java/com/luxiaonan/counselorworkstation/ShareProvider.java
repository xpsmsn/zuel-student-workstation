package com.luxiaonan.counselorworkstation;

import android.content.ContentProvider;
import android.content.ContentValues;
import android.database.Cursor;
import android.net.Uri;
import android.os.Environment;
import android.os.ParcelFileDescriptor;

import java.io.File;
import java.io.FileNotFoundException;

/**
 * 只为本应用产生的文件提供 content:// 出口：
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
        java.util.List<String> segs = uri.getPathSegments();
        if (segs == null || segs.isEmpty()) throw new FileNotFoundException("bad uri");
        String kind = segs.get(0);
        String name = segs.get(segs.size() - 1);
        name = name == null ? "" : name.replace('\\', '/');
        int k = name.lastIndexOf('/');
        if (k >= 0) name = name.substring(k + 1);
        if (name.isEmpty()) throw new FileNotFoundException("bad uri");

        File dir;
        if ("pub".equals(kind)) {
            /* 公共下载目录里的导出文件（Android 9 及以下走这条打开） */
            dir = new File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS),
                    "鹿晓南工作台");
        } else if ("priv".equals(kind)) {
            /* 应用专属目录里的兜底导出 */
            dir = getContext().getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS);
            if (dir == null) dir = new File(getContext().getFilesDir(), "downloads");
        } else {
            dir = new File(getContext().getCacheDir(), "capture");
        }
        return new File(dir, name);
    }

    @Override
    public String getType(Uri uri) {
        String n = uri.getLastPathSegment();
        String k = n == null ? "" : n.toLowerCase(java.util.Locale.ROOT);
        if (k.endsWith(".png")) return "image/png";
        if (k.endsWith(".csv")) return "text/csv";
        if (k.endsWith(".json")) return "application/json";
        if (k.endsWith(".xlsx")) return "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet";
        if (k.endsWith(".xls")) return "application/vnd.ms-excel";
        if (k.endsWith(".pdf")) return "application/pdf";
        if (k.endsWith(".txt")) return "text/plain";
        if (k.endsWith(".html") || k.endsWith(".htm")) return "text/html";
        if (k.endsWith(".png")) return "image/png";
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
