package com.winlator.widget;

import android.annotation.SuppressLint;
import android.content.Context;
import android.graphics.Rect;
import android.view.SurfaceHolder;
import android.view.SurfaceView;
import android.view.ViewGroup;
import android.widget.FrameLayout;
import androidx.annotation.NonNull;

import app.gamenative.wow.debug.DevLog;
import com.winlator.renderer.ASurfaceRenderer;
import com.winlator.renderer.ViewTransformation;
import com.winlator.renderer.VulkanRenderer;
import com.winlator.renderer.XServerRenderer;
import com.winlator.xserver.Drawable;
import com.winlator.xserver.XServer;

import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

@SuppressLint("ViewConstructor")
public class XServerView extends SurfaceView implements SurfaceHolder.Callback, XServerRendererView {
    private static final long REPEAT_RESIZE_MS = 700;
    private XServerRenderer renderer;
    private final XServer xServer;
    private final ExecutorService eventExecutor = Executors.newSingleThreadExecutor();
    private int frameRateLimit = 0;
    private String surfaceSize = "";
    private final Runnable repeatResize = () -> {
        Rect frame = getHolder().getSurfaceFrame();
        if (renderer instanceof VulkanRenderer vkRenderer) vkRenderer.onSurfaceChanged(frame.width(), frame.height());
    };

    public XServerView(Context context, XServer xServer, String selectedRenderer) {
        super(context);
        setLayoutParams(new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));
        getHolder().addCallback(this);
        this.xServer = xServer;
        if (selectedRenderer.equalsIgnoreCase("vulkan")) {
            Drawable.DRAWABLE_ASR_MODE(false);
            renderer = new VulkanRenderer(this, xServer);
        } else if (selectedRenderer.equalsIgnoreCase("surfaceflinger")) {
            Drawable.DRAWABLE_ASR_MODE(true);
            renderer = new ASurfaceRenderer(this, xServer);
        }
    }

    // As it is without a fixed surface size, which SurfaceView would otherwise take for the size of the view too.
    @Override
    protected void onMeasure(int widthMeasureSpec, int heightMeasureSpec) {
        setMeasuredDimension(getDefaultSize(0, widthMeasureSpec), getDefaultSize(0, heightMeasureSpec));
    }

    @Override
    protected void onSizeChanged(int width, int height, int oldWidth, int oldHeight) {
        super.onSizeChanged(width, height, oldWidth, oldHeight);
        updateSurfaceSize();
    }

    /** The surface can have another size than the view, so what follows the screen's shape has to ask the view. */
    public boolean isGameSizeTrial() { return renderer instanceof VulkanRenderer vkRenderer && vkRenderer.isGameSizeTrial(); }

    /** Dev trial renderer_game_size: a surface at the game's size, which the display scales up. The view keeps its size, so touch does too. */
    public void updateSurfaceSize() {
        if (!isGameSizeTrial() || !(renderer instanceof VulkanRenderer vkRenderer)) return;
        int[] size = vkRenderer.needsNativeSurface() ? null
            : ViewTransformation.gameSizeSurface(getWidth(), getHeight(), xServer.screenInfo.width, xServer.screenInfo.height);
        if (size == null) getHolder().setSizeFromLayout();
        else getHolder().setFixedSize(size[0], size[1]);
        String now = size == null ? "the view's size" : size[0] + "x" + size[1];
        if (now.equals(surfaceSize)) return;
        surfaceSize = now;
        DevLog.INSTANCE.session("game surface: " + now + " in a view of " + getWidth() + "x" + getHeight());
    }

    public XServer getxServer() {
        return xServer;
    }

    public XServerRenderer getRenderer() {
        return renderer;
    }

    @Override
    public void surfaceCreated(@NonNull SurfaceHolder holder) {
        if (renderer instanceof VulkanRenderer vkRenderer) {
            vkRenderer.onSurfaceCreated(holder.getSurface());
        }
        if (renderer instanceof ASurfaceRenderer scRenderer) {
            scRenderer.onSurfaceCreated(holder.getSurface());
        }
    }

    @Override
    public void surfaceChanged(@NonNull SurfaceHolder holder, int format, int width, int height) {
        if (renderer instanceof VulkanRenderer vkRenderer) {
            vkRenderer.onSurfaceChanged(width, height);
            // The swapchain can be rebuilt before a live surface's new size reaches it, and would keep the old one. After gi4c0.
            if (vkRenderer.isGameSizeTrial()) {
                removeCallbacks(repeatResize);
                postDelayed(repeatResize, REPEAT_RESIZE_MS);
            }
        }
        if (renderer instanceof ASurfaceRenderer aRenderer) {
            aRenderer.onSurfaceChanged(width, height);
        }
    }

    @Override
    public void surfaceDestroyed(@NonNull SurfaceHolder holder) {
        removeCallbacks(repeatResize);
        if (renderer instanceof VulkanRenderer vkRenderer) {
            vkRenderer.onSurfaceDestroyed();
        }
        if (renderer instanceof ASurfaceRenderer aRenderer) {
            aRenderer.onSurfaceDestroyed();
        }
    }

    public void queueEvent(Runnable r) {
        eventExecutor.execute(r);
    }

    public void onPause() {}
    public void onResume() {}

    public int getFrameRateLimit() {
        return frameRateLimit;
    }

    public void setFrameRateLimit(int frameRateLimit) {
        this.frameRateLimit = Math.max(0, frameRateLimit);
        if (renderer instanceof VulkanRenderer vkRenderer) {
            vkRenderer.setFpsLimit(this.frameRateLimit);
        }
    }

    public void requestRender() {
        if (renderer instanceof VulkanRenderer vkRenderer) {
            vkRenderer.queueSceneUpdate();
        }
        if (renderer instanceof ASurfaceRenderer aRenderer) {
            aRenderer.updateScene();
        }
    }
}
