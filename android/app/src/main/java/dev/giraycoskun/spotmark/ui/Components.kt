package dev.giraycoskun.spotmark.ui

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.giraycoskun.spotmark.core.Category
import dev.giraycoskun.spotmark.core.Place

@Composable
fun SpotmarkCard(
    modifier: Modifier = Modifier,
    cornerRadius: Dp = 20.dp,
    content: @Composable () -> Unit
) {
    Surface(
        modifier = modifier,
        shape = RoundedCornerShape(cornerRadius),
        color = SpotTheme.Surface,
        border = BorderStroke(1.dp, SpotTheme.Hairline.copy(alpha = 0.9f)),
        shadowElevation = 2.dp,
        tonalElevation = 0.dp,
        content = content
    )
}

@Composable
fun SectionLabel(text: String, modifier: Modifier = Modifier) {
    Text(
        text = text.uppercase(),
        modifier = modifier,
        style = MaterialTheme.typography.labelSmall.copy(
            letterSpacing = 1.2.sp,
            fontWeight = FontWeight.Bold,
            color = SpotTheme.SecondaryInk
        )
    )
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun CategoryPill(
    name: String,
    colorHex: String,
    selected: Boolean = false,
    modifier: Modifier = Modifier,
    onClick: (() -> Unit)? = null
) {
    val color = colorFromHex(colorHex)
    val shape = RoundedCornerShape(50)
    val base = modifier
        .clip(shape)
        .background(if (selected) color else color.copy(alpha = 0.13f))
    val clickable = if (onClick != null) base.clickable { onClick() } else base
    Row(
        modifier = clickable.padding(horizontal = 11.dp, vertical = 7.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        Box(
            Modifier
                .size(7.dp)
                .clip(CircleShape)
                .background(if (selected) Color.White.copy(alpha = 0.92f) else color)
        )
        Text(
            text = name,
            style = MaterialTheme.typography.labelMedium,
            color = if (selected) Color.White else SpotTheme.Ink,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
    }
}

@Composable
fun CategoryPill(category: Category, selected: Boolean = false, modifier: Modifier = Modifier, onClick: (() -> Unit)? = null) {
    CategoryPill(category.name, category.colorHex, selected, modifier, onClick)
}

@Composable
fun TagChip(
    name: String,
    selected: Boolean = false,
    showHash: Boolean = true,
    modifier: Modifier = Modifier,
    onClick: (() -> Unit)? = null
) {
    val shape = RoundedCornerShape(50)
    val base = modifier
        .clip(shape)
        .background(if (selected) SpotTheme.Ink else SpotTheme.SurfaceMuted)
    val clickable = if (onClick != null) base.clickable { onClick() } else base
    Text(
        text = if (showHash) "#$name" else name,
        modifier = clickable.padding(horizontal = 10.dp, vertical = 6.dp),
        style = MaterialTheme.typography.labelMedium,
        color = if (selected) Color.White else SpotTheme.SecondaryInk,
        maxLines = 1,
        overflow = TextOverflow.Ellipsis
    )
}

@Composable
fun FilterChip(title: String, selected: Boolean, modifier: Modifier = Modifier, onClick: () -> Unit) {
    val shape = RoundedCornerShape(50)
    Surface(
        modifier = modifier
            .clip(shape)
            .clickable { onClick() },
        shape = shape,
        color = if (selected) SpotTheme.Ink else SpotTheme.Surface,
        border = if (selected) null else BorderStroke(1.dp, SpotTheme.Hairline)
    ) {
        Text(
            text = title,
            modifier = Modifier.padding(horizontal = 12.dp, vertical = 8.dp),
            style = MaterialTheme.typography.labelMedium,
            color = if (selected) Color.White else SpotTheme.Ink,
            maxLines = 1
        )
    }
}

@Composable
fun NeedsReviewPill(modifier: Modifier = Modifier) {
    Row(
        modifier = modifier
            .clip(RoundedCornerShape(50))
            .background(SpotTheme.WarningBackground)
            .padding(horizontal = 8.dp, vertical = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        Text(
            text = "Needs review",
            style = MaterialTheme.typography.labelSmall.copy(fontWeight = FontWeight.Bold),
            color = SpotTheme.Warning
        )
    }
}

@Composable
fun MissingDetailsBanner(text: String, modifier: Modifier = Modifier, review: Boolean = false) {
    Row(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(15.dp))
            .background(SpotTheme.WarningBackground.copy(alpha = if (review) 1f else 0.72f))
            .padding(13.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Text("!", style = MaterialTheme.typography.titleMedium, color = SpotTheme.Warning)
        Column(verticalArrangement = Arrangement.spacedBy(3.dp), modifier = Modifier.weight(1f)) {
            Text(
                text = if (review) "Needs review" else "Some details are missing",
                style = MaterialTheme.typography.titleSmall,
                color = SpotTheme.Ink
            )
            Text(
                text = text,
                style = MaterialTheme.typography.bodySmall,
                color = SpotTheme.SecondaryInk
            )
        }
    }
}

@Composable
fun SpotSearchField(
    value: String,
    onValueChange: (String) -> Unit,
    modifier: Modifier = Modifier,
    placeholder: String = "Search places, cities, tags, notes"
) {
    Row(
        modifier = modifier
            .fillMaxWidth()
            .height(46.dp)
            .clip(RoundedCornerShape(15.dp))
            .background(SpotTheme.Surface)
            .border(1.dp, SpotTheme.Hairline, RoundedCornerShape(15.dp))
            .padding(start = 13.dp, end = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(9.dp)
    ) {
        Icon(
            imageVector = Icons.Rounded.Search,
            contentDescription = null,
            tint = SpotTheme.SecondaryInk,
            modifier = Modifier.size(19.dp)
        )
        Box(Modifier.weight(1f)) {
            if (value.isEmpty()) {
                Text(
                    text = placeholder,
                    style = MaterialTheme.typography.bodyMedium,
                    color = SpotTheme.TertiaryInk,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
            BasicTextField(
                value = value,
                onValueChange = onValueChange,
                modifier = Modifier
                    .fillMaxWidth()
                    .semantics { contentDescription = "Search places" },
                singleLine = true,
                textStyle = TextStyle(color = SpotTheme.Ink, fontSize = 14.sp),
                cursorBrush = SolidColor(SpotTheme.Accent),
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search, autoCorrectEnabled = false),
                keyboardActions = KeyboardActions(onSearch = {})
            )
        }
        if (value.isNotEmpty()) {
            IconButton(
                onClick = { onValueChange("") },
                modifier = Modifier
                    .size(38.dp)
                    .semantics { contentDescription = "Clear search" }
            ) {
                Icon(Icons.Rounded.Close, contentDescription = null, tint = SpotTheme.TertiaryInk, modifier = Modifier.size(18.dp))
            }
        }
    }
}

@Composable
fun SpotField(
    value: String,
    onValueChange: (String) -> Unit,
    placeholder: String,
    modifier: Modifier = Modifier,
    singleLine: Boolean = true,
    minLines: Int = 1,
    maxLines: Int = if (singleLine) 1 else 6,
    keyboardOptions: KeyboardOptions = KeyboardOptions.Default,
    label: String? = null,
    textStyle: TextStyle? = null,
    semanticLabel: String? = null,
    visualTransformation: VisualTransformation = VisualTransformation.None
) {
    val style = textStyle ?: MaterialTheme.typography.bodyMedium
    Column(modifier = modifier, verticalArrangement = Arrangement.spacedBy(5.dp)) {
        if (label != null) {
            Text(label, style = MaterialTheme.typography.labelMedium, color = SpotTheme.SecondaryInk)
        }
        BasicTextField(
            value = value,
            onValueChange = onValueChange,
            modifier = Modifier
                .fillMaxWidth()
                .then(
                    if (semanticLabel != null) Modifier.semantics { contentDescription = semanticLabel } else Modifier
                )
                .clip(RoundedCornerShape(14.dp))
                .background(SpotTheme.Surface)
                .border(1.dp, SpotTheme.Hairline, RoundedCornerShape(14.dp))
                .padding(horizontal = 13.dp, vertical = 12.dp),
            singleLine = singleLine,
            minLines = minLines,
            maxLines = maxLines,
            textStyle = style.copy(color = SpotTheme.Ink),
            cursorBrush = SolidColor(SpotTheme.Accent),
            keyboardOptions = keyboardOptions,
            visualTransformation = visualTransformation,
            decorationBox = { inner ->
                Box {
                    if (value.isEmpty()) {
                        Text(placeholder, style = style, color = SpotTheme.TertiaryInk, maxLines = if (singleLine) 1 else 3)
                    }
                    inner()
                }
            }
        )
    }
}

@Composable
fun SpotPrimaryButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    icon: ImageVector? = null,
    enabled: Boolean = true,
    containerColor: Color = SpotTheme.Accent,
    contentColor: Color = Color.White
) {
    Button(
        onClick = onClick,
        modifier = modifier.fillMaxWidth().height(52.dp),
        enabled = enabled,
        shape = RoundedCornerShape(16.dp),
        colors = ButtonDefaults.buttonColors(
            containerColor = containerColor,
            contentColor = contentColor,
            disabledContainerColor = containerColor.copy(alpha = 0.4f),
            disabledContentColor = contentColor.copy(alpha = 0.75f)
        ),
        contentPadding = PaddingValues(horizontal = 16.dp, vertical = 10.dp)
    ) {
        if (icon != null) {
            Icon(icon, contentDescription = null, modifier = Modifier.size(18.dp))
            Spacer(Modifier.width(8.dp))
        }
        Text(text, style = MaterialTheme.typography.labelLarge)
    }
}

@Composable
fun SpotSecondaryButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    icon: ImageVector? = null,
    enabled: Boolean = true
) {
    OutlinedButton(
        onClick = onClick,
        modifier = modifier.height(48.dp),
        enabled = enabled,
        shape = RoundedCornerShape(14.dp),
        border = BorderStroke(1.dp, SpotTheme.Hairline),
        colors = ButtonDefaults.outlinedButtonColors(
            containerColor = SpotTheme.Surface,
            contentColor = SpotTheme.Ink,
            disabledContentColor = SpotTheme.TertiaryInk
        ),
        contentPadding = PaddingValues(horizontal = 12.dp, vertical = 8.dp)
    ) {
        if (icon != null) {
            Icon(icon, contentDescription = null, modifier = Modifier.size(17.dp))
            Spacer(Modifier.width(6.dp))
        }
        Text(text, style = MaterialTheme.typography.labelMedium, maxLines = 1)
    }
}

@Composable
fun CircleIconButton(
    icon: ImageVector,
    contentDescription: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    background: Color = SpotTheme.Surface,
    tint: Color = SpotTheme.Ink,
    border: Boolean = true,
    size: Dp = 42.dp,
    iconSize: Dp = 19.dp
) {
    Surface(
        modifier = modifier
            .size(size)
            .clip(CircleShape)
            .clickable { onClick() }
            .semantics { this.contentDescription = contentDescription },
        shape = CircleShape,
        color = background,
        border = if (border) BorderStroke(1.dp, SpotTheme.Hairline) else null
    ) {
        Box(contentAlignment = Alignment.Center) {
            Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(iconSize))
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun FlowRowCompat(
    modifier: Modifier = Modifier,
    horizontalSpacing: Dp = 7.dp,
    verticalSpacing: Dp = 7.dp,
    content: @Composable () -> Unit
) {
    FlowRow(
        modifier = modifier,
        horizontalArrangement = Arrangement.spacedBy(horizontalSpacing),
        verticalArrangement = Arrangement.spacedBy(verticalSpacing)
    ) { content() }
}

@Composable
fun HorizontalChipsRow(modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    Row(
        modifier = modifier
            .horizontalScroll(rememberScrollState())
            .padding(horizontal = 20.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically
    ) { content() }
}

fun notePreview(note: String): String =
    note.split('\n').map { it.trim() }.filter { it.isNotEmpty() }.joinToString(" · ")

fun categoryAccent(categories: List<Category>): Color =
    categories.firstOrNull()?.let { colorFromHex(it.colorHex) } ?: SpotTheme.Teal

fun Place.asDetailSubtitle(): String = displayLocation.ifBlank { "No city or address yet" }
