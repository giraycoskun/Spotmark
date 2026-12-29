package dev.giraycoskun.spotmark.ui

import android.graphics.BlurMaskFilter
import android.graphics.Canvas
import android.graphics.ColorFilter
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PixelFormat
import android.graphics.drawable.Drawable

/** Teardrop map pin drawn with Canvas so markers match Spotmark's colors and selection state. */
class PinDrawable(
    private val color: Int,
    private val selected: Boolean,
    density: Float
) : Drawable() {
    private val sizePx = ((if (selected) 46f else 36f) * density).toInt().coerceAtLeast(1)
    private val whiteFill = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = android.graphics.Color.WHITE }
    private val colorFill = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = this@PinDrawable.color }
    private val shadowPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = 0x33000000
        maskFilter = BlurMaskFilter(sizePx * 0.055f, BlurMaskFilter.Blur.NORMAL)
    }
    private var alphaValue = 255

    override fun getIntrinsicWidth(): Int = sizePx
    override fun getIntrinsicHeight(): Int = sizePx

    override fun draw(canvas: Canvas) {
        val w = bounds.width().toFloat()
        val h = bounds.height().toFloat()
        if (w <= 0f || h <= 0f) return
        // osmdroid sets non-zero left/top bounds for each marker, so draw relative to bounds.left/top.
        val cx = w / 2f
        val stroke = w * 0.05f
        val outerRadius = w * 0.33f
        val outerCy = outerRadius + stroke + w * 0.035f
        val tipY = h - w * 0.035f

        fun pinPath(radius: Float, cy: Float, tip: Float): Path {
            val path = Path()
            path.addCircle(cx, cy, radius, Path.Direction.CW)
            val baseY = cy + radius * 0.60f
            val halfBase = radius * 0.78f
            path.moveTo(cx - halfBase, baseY)
            path.lineTo(cx + halfBase, baseY)
            path.lineTo(cx, tip)
            path.close()
            return path
        }

        whiteFill.alpha = alphaValue
        colorFill.alpha = alphaValue
        shadowPaint.alpha = (alphaValue * 0.22f).toInt()

        canvas.save()
        canvas.translate(bounds.left.toFloat(), bounds.top.toFloat())
        canvas.save()
        canvas.translate(0f, w * 0.025f)
        canvas.drawPath(pinPath(outerRadius + stroke, outerCy, tipY), shadowPaint)
        canvas.restore()

        canvas.drawPath(pinPath(outerRadius + stroke, outerCy, tipY), whiteFill)
        canvas.drawPath(pinPath(outerRadius, outerCy, tipY - stroke * 1.25f), colorFill)
        canvas.drawCircle(cx, outerCy, outerRadius * 0.30f, whiteFill)
        canvas.restore()
    }

    override fun setAlpha(alpha: Int) {
        alphaValue = alpha.coerceIn(0, 255)
    }

    override fun setColorFilter(colorFilter: ColorFilter?) {
        whiteFill.colorFilter = colorFilter
        colorFill.colorFilter = colorFilter
    }

    @Deprecated("Deprecated in Java")
    override fun getOpacity(): Int = PixelFormat.TRANSLUCENT
}
