package com.winlator.renderer;

public class ViewTransformation {
    public int viewOffsetX;
    public int viewOffsetY;
    public int viewWidth;
    public int viewHeight;
    public float aspect;
    public float sceneScaleX;
    public float sceneScaleY;
    public float sceneOffsetX;
    public float sceneOffsetY;

    /**
     * The surface a game of inner size needs to fill a view of outer size: the game at its own size, and the borders the view's
     * shape leaves, an even number of pixels wide so the game lands on whole pixels. Null when that isn't smaller than the view.
     */
    public static int[] gameSizeSurface(int outerWidth, int outerHeight, int innerWidth, int innerHeight) {
        if (outerWidth <= 0 || outerHeight <= 0 || innerWidth <= 0 || innerHeight <= 0) return null;
        float scale = Math.min((float)outerWidth / innerWidth, (float)outerHeight / innerHeight);
        if (scale <= 1.0f) return null;
        int width = innerWidth + 2 * Math.round((outerWidth / scale - innerWidth) * 0.5f);
        int height = innerHeight + 2 * Math.round((outerHeight / scale - innerHeight) * 0.5f);
        return new int[] {width, height};
    }

    public void update(int outerWidth, int outerHeight, int innerWidth, int innerHeight) {
        aspect = Math.min((float)outerWidth / innerWidth, (float)outerHeight / innerHeight);
        viewWidth = (int)Math.ceil(innerWidth * aspect);
        viewHeight = (int)Math.ceil(innerHeight * aspect);
        viewOffsetX = (int)((outerWidth - innerWidth * aspect) * 0.5f);
        viewOffsetY = (int)((outerHeight - innerHeight * aspect) * 0.5f);

        sceneScaleX = (innerWidth * aspect) / outerWidth;
        sceneScaleY = (innerHeight * aspect) / outerHeight;
        sceneOffsetX = (innerWidth - innerWidth * sceneScaleX) * 0.5f;
        sceneOffsetY = (innerHeight - innerHeight * sceneScaleY) * 0.5f;
    }
}
