/*
 * text_bridge.c — Swappable typography & complex-script shaping helper.
 *
 * Uses Pango + HarfBuzz + Cairo + Fontconfig to render ANY installed system font
 * (plus custom .ttf/.otf/.ttc files dropped in `fonts/`) across ALL scripts
 * (Latin, Hindi/Devanagari, Marathi, Tamil, Bengali, Arabic RTL, CJK, Color Emoji)
 * with weights (100-900), italics, letter-spacing, word-wrap, linear gradients,
 * outer strokes, and soft Gaussian-approximated drop shadows / neon glows.
 *
 * Keeping this as a tiny standalone boundary tool (mirroring `render.sh` for ffmpeg)
 * lets the Blood engine stay 100% pure zero-FFI while gaining studio typography.
 *
 * Build:
 *   cc -O2 tools/text_bridge.c -o tools/text_bridge $(pkg-config --cflags --libs pangocairo fontconfig) -lm
 *
 * Run:
 *   ./tools/text_bridge <manifest.txt> <cache_dir> [fonts_dir]
 */
#include <cairo.h>
#include <dirent.h>
#include <fontconfig/fontconfig.h>
#include <math.h>
#include <pango/pangocairo.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>

typedef struct {
    double r, g, b, a;
    int valid;
} Color;

typedef struct {
    char key[256];
    char out[1024];
    char font[256];
    int weight;
    char style[32];
    double size;
    double letter_spacing;
    double line_height;
    int max_width;
    char align[16];
    Color color;
    Color grad_end;
    double grad_angle;
    Color stroke_color;
    double stroke_width;
    Color shadow_color;
    int shadow_blur;
    double shadow_x;
    double shadow_y;
    char *text;
} TextJob;

static void reset_job(TextJob *j) {
    if (j->text) {
        free(j->text);
    }
    memset(j, 0, sizeof(*j));
    strcpy(j->font, "Inter");
    j->weight = 600;
    strcpy(j->style, "normal");
    j->size = 42.0;
    j->line_height = 1.18;
    strcpy(j->align, "left");
    j->color = (Color){0.96, 0.97, 0.99, 1.0, 1};
}

static int hex_val(char c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}

static Color parse_hex_color(const char *s) {
    Color c = {0, 0, 0, 1.0, 0};
    if (!s || !*s) return c;
    if (*s == '#') s++;
    size_t len = strlen(s);
    if (len == 3) {
        int r = hex_val(s[0]), g = hex_val(s[1]), b = hex_val(s[2]);
        if (r < 0 || g < 0 || b < 0) return c;
        c.r = (r * 17) / 255.0;
        c.g = (g * 17) / 255.0;
        c.b = (b * 17) / 255.0;
        c.a = 1.0;
        c.valid = 1;
    } else if (len == 6 || len == 8) {
        int v[8];
        for (size_t i = 0; i < len; i++) {
            v[i] = hex_val(s[i]);
            if (v[i] < 0) return c;
        }
        c.r = (v[0] * 16 + v[1]) / 255.0;
        c.g = (v[2] * 16 + v[3]) / 255.0;
        c.b = (v[4] * 16 + v[5]) / 255.0;
        c.a = (len == 8) ? (v[6] * 16 + v[7]) / 255.0 : 1.0;
        c.valid = 1;
    }
    return c;
}

static char *unescape_text(const char *src) {
    size_t len = strlen(src);
    char *dst = (char *)malloc(len + 1);
    size_t o = 0;
    for (size_t i = 0; i < len; i++) {
        if (src[i] == '\\' && i + 1 < len) {
            if (src[i + 1] == 'n') {
                dst[o++] = '\n';
                i++;
                continue;
            } else if (src[i + 1] == 't') {
                dst[o++] = '\t';
                i++;
                continue;
            } else if (src[i + 1] == '\\') {
                dst[o++] = '\\';
                i++;
                continue;
            }
        }
        dst[o++] = src[i];
    }
    dst[o] = '\0';
    return dst;
}

static void load_custom_fonts(const char *fonts_dir) {
    if (!fonts_dir || !*fonts_dir) return;
    DIR *dir = opendir(fonts_dir);
    if (!dir) return;
    FcConfig *fc = FcConfigGetCurrent();
    struct dirent *ent;
    while ((ent = readdir(dir)) != NULL) {
        const char *name = ent->d_name;
        size_t n = strlen(name);
        if (n < 5) continue;
        const char *ext = name + n - 4;
        if (strcasecmp(ext, ".ttf") == 0 || strcasecmp(ext, ".otf") == 0 || strcasecmp(ext, ".ttc") == 0) {
            char full[1024];
            snprintf(full, sizeof(full), "%s/%s", fonts_dir, name);
            FcConfigAppFontAddFile(fc, (const FcChar8 *)full);
        }
    }
    closedir(dir);
}

/* Fast separable 3-pass box blur over an ARGB32 surface alpha channel. */
static void blur_surface_alpha(cairo_surface_t *surf, int radius) {
    if (radius <= 0) return;
    cairo_surface_flush(surf);
    int w = cairo_image_surface_get_width(surf);
    int h = cairo_image_surface_get_height(surf);
    int stride = cairo_image_surface_get_stride(surf);
    unsigned char *data = cairo_image_surface_get_data(surf);
    unsigned char *src_a = (unsigned char *)malloc((size_t)w * (size_t)h);
    unsigned char *tmp_a = (unsigned char *)malloc((size_t)w * (size_t)h);
    if (!src_a || !tmp_a) {
        free(src_a);
        free(tmp_a);
        return;
    }

    for (int y = 0; y < h; y++) {
        unsigned char *row = data + y * stride;
        for (int x = 0; x < w; x++) {
            src_a[y * w + x] = row[x * 4 + 3];
        }
    }

    int diam = radius * 2 + 1;
    for (int pass = 0; pass < 3; pass++) {
        /* Horizontal pass */
        for (int y = 0; y < h; y++) {
            int sum = 0;
            for (int k = -radius; k <= radius; k++) {
                int sx = k < 0 ? 0 : (k >= w ? w - 1 : k);
                sum += src_a[y * w + sx];
            }
            for (int x = 0; x < w; x++) {
                tmp_a[y * w + x] = (unsigned char)(sum / diam);
                int x_out = x - radius;
                int x_in = x + radius + 1;
                if (x_out < 0) x_out = 0;
                if (x_in >= w) x_in = w - 1;
                sum += src_a[y * w + x_in] - src_a[y * w + x_out];
            }
        }
        /* Vertical pass */
        for (int x = 0; x < w; x++) {
            int sum = 0;
            for (int k = -radius; k <= radius; k++) {
                int sy = k < 0 ? 0 : (k >= h ? h - 1 : k);
                sum += tmp_a[sy * w + x];
            }
            for (int y = 0; y < h; y++) {
                src_a[y * w + x] = (unsigned char)(sum / diam);
                int y_out = y - radius;
                int y_in = y + radius + 1;
                if (y_out < 0) y_out = 0;
                if (y_in >= h) y_in = h - 1;
                sum += tmp_a[y_in * w + x] - tmp_a[y_out * w + x];
            }
        }
    }

    for (int y = 0; y < h; y++) {
        unsigned char *row = data + y * stride;
        for (int x = 0; x < w; x++) {
            unsigned char a = src_a[y * w + x];
            row[x * 4 + 3] = a;
        }
    }
    free(src_a);
    free(tmp_a);
    cairo_surface_mark_dirty(surf);
}

static int render_job(const TextJob *j, FILE *metrics) {
    if (!j->text || !*j->text || !*j->out) return 0;

    cairo_surface_t *probe_s = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, 8, 8);
    cairo_t *probe_cr = cairo_create(probe_s);
    cairo_font_options_t *fo = cairo_font_options_create();
    cairo_font_options_set_antialias(fo, CAIRO_ANTIALIAS_GRAY);
    cairo_font_options_set_hint_style(fo, CAIRO_HINT_STYLE_NONE);
    cairo_font_options_set_hint_metrics(fo, CAIRO_HINT_METRICS_OFF);
    cairo_set_font_options(probe_cr, fo);
    PangoLayout *layout = pango_cairo_create_layout(probe_cr);
    pango_cairo_context_set_font_options(pango_layout_get_context(layout), fo);
    cairo_font_options_destroy(fo);

    PangoFontDescription *desc = pango_font_description_new();
    pango_font_description_set_family(desc, j->font);
    pango_font_description_set_weight(desc, (PangoWeight)(j->weight > 0 ? j->weight : 400));
    if (strcasecmp(j->style, "italic") == 0) {
        pango_font_description_set_style(desc, PANGO_STYLE_ITALIC);
    } else if (strcasecmp(j->style, "oblique") == 0) {
        pango_font_description_set_style(desc, PANGO_STYLE_OBLIQUE);
    } else {
        pango_font_description_set_style(desc, PANGO_STYLE_NORMAL);
    }
    pango_font_description_set_absolute_size(desc, j->size * PANGO_SCALE);
    pango_layout_set_font_description(layout, desc);

    if (fabs(j->letter_spacing) > 0.001) {
        PangoAttrList *attrs = pango_attr_list_new();
        pango_attr_list_insert(attrs, pango_attr_letter_spacing_new((int)(j->letter_spacing * PANGO_SCALE)));
        pango_layout_set_attributes(layout, attrs);
        pango_attr_list_unref(attrs);
    }
    if (j->max_width > 0) {
        pango_layout_set_width(layout, j->max_width * PANGO_SCALE);
        pango_layout_set_wrap(layout, PANGO_WRAP_WORD_CHAR);
    }
    if (strcasecmp(j->align, "center") == 0) {
        pango_layout_set_alignment(layout, PANGO_ALIGN_CENTER);
    } else if (strcasecmp(j->align, "right") == 0) {
        pango_layout_set_alignment(layout, PANGO_ALIGN_RIGHT);
    } else {
        pango_layout_set_alignment(layout, PANGO_ALIGN_LEFT);
    }
    if (j->line_height > 0.5) {
        double extra = (j->line_height - 1.0) * j->size;
        pango_layout_set_spacing(layout, (int)(extra * PANGO_SCALE));
    }

    pango_layout_set_text(layout, j->text, -1);

    PangoRectangle ink, logical;
    pango_layout_get_pixel_extents(layout, &ink, &logical);

    int min_x = ink.x < logical.x ? ink.x : logical.x;
    int min_y = ink.y < logical.y ? ink.y : logical.y;
    int max_x = (ink.x + ink.width) > (logical.x + logical.width) ? (ink.x + ink.width) : (logical.x + logical.width);
    int max_y = (ink.y + ink.height) > (logical.y + logical.height) ? (ink.y + ink.height) : (logical.y + logical.height);

    int shadow_pad = j->shadow_color.valid ? (j->shadow_blur * 2 + (int)ceil(fabs(j->shadow_x)) + (int)ceil(fabs(j->shadow_y)) + 6) : 0;
    int stroke_pad = (j->stroke_color.valid && j->stroke_width > 0.0) ? (int)ceil(j->stroke_width * 2.0) + 2 : 0;
    int pad = (shadow_pad > stroke_pad ? shadow_pad : stroke_pad) + 8;

    int w = (max_x - min_x) + pad * 2;
    int h = (max_y - min_y) + pad * 2;
    if (w < 4) w = 4;
    if (h < 4) h = 4;
    if (w > 4096) w = 4096;
    if (h > 4096) h = 4096;

    double draw_x = pad - min_x;
    double draw_y = pad - min_y;

    cairo_surface_t *surf = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, w, h);
    cairo_t *cr = cairo_create(surf);
    cairo_set_operator(cr, CAIRO_OPERATOR_OVER);

    /* 1. Soft Gaussian-approximated drop shadow / glow */
    if (j->shadow_color.valid && j->shadow_color.a > 0.001) {
        cairo_surface_t *sh_mask = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, w, h);
        cairo_t *sh_cr = cairo_create(sh_mask);
        cairo_move_to(sh_cr, draw_x + j->shadow_x, draw_y + j->shadow_y);
        cairo_set_source_rgba(sh_cr, 1.0, 1.0, 1.0, 1.0);
        pango_cairo_show_layout(sh_cr, layout);
        cairo_destroy(sh_cr);

        if (j->shadow_blur > 0) {
            blur_surface_alpha(sh_mask, j->shadow_blur);
        }
        cairo_set_source_rgba(cr, j->shadow_color.r, j->shadow_color.g, j->shadow_color.b, j->shadow_color.a);
        cairo_mask_surface(cr, sh_mask, 0, 0);
        cairo_surface_destroy(sh_mask);
    }

    /* 2. Outer stroke (when requested) */
    if (j->stroke_color.valid && j->stroke_width > 0.05) {
        cairo_move_to(cr, draw_x, draw_y);
        pango_cairo_layout_path(cr, layout);
        cairo_set_source_rgba(cr, j->stroke_color.r, j->stroke_color.g, j->stroke_color.b, j->stroke_color.a);
        cairo_set_line_width(cr, j->stroke_width * 2.0);
        cairo_set_line_join(cr, CAIRO_LINE_JOIN_ROUND);
        cairo_set_line_cap(cr, CAIRO_LINE_CAP_ROUND);
        cairo_stroke(cr);
    }

    /* 3. Foreground fill: gradient mask OR full-color Pango draw (preserves Color Emoji!) */
    if (j->grad_end.valid) {
        cairo_surface_t *fg_mask = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, w, h);
        cairo_t *fg_cr = cairo_create(fg_mask);
        cairo_move_to(fg_cr, draw_x, draw_y);
        cairo_set_source_rgba(fg_cr, 1.0, 1.0, 1.0, 1.0);
        pango_cairo_show_layout(fg_cr, layout);
        cairo_destroy(fg_cr);

        double rad = j->grad_angle * M_PI / 180.0;
        double dx = cos(rad) * (w * 0.5);
        double dy = sin(rad) * (h * 0.5);
        cairo_pattern_t *pat = cairo_pattern_create_linear(w * 0.5 - dx, h * 0.5 - dy, w * 0.5 + dx, h * 0.5 + dy);
        cairo_pattern_add_color_stop_rgba(pat, 0.0, j->color.r, j->color.g, j->color.b, j->color.a);
        cairo_pattern_add_color_stop_rgba(pat, 1.0, j->grad_end.r, j->grad_end.g, j->grad_end.b, j->grad_end.a);
        cairo_set_source(cr, pat);
        cairo_mask_surface(cr, fg_mask, 0, 0);
        /* Colour emoji ignore the source colour, so a transparent source
           repaints them over the gradient and leaves other glyphs as they are. */
        cairo_move_to(cr, draw_x, draw_y);
        cairo_set_source_rgba(cr, 0.0, 0.0, 0.0, 0.0);
        pango_cairo_show_layout(cr, layout);
        cairo_pattern_destroy(pat);
        cairo_surface_destroy(fg_mask);
    } else {
        cairo_move_to(cr, draw_x, draw_y);
        cairo_set_source_rgba(cr, j->color.r, j->color.g, j->color.b, j->color.a);
        pango_cairo_show_layout(cr, layout);
    }

    cairo_status_t st = cairo_surface_write_to_png(surf, j->out);
    if (st == CAIRO_STATUS_SUCCESS && metrics) {
        fprintf(metrics, "%s\t%d\t%d\t%d\n", j->key, w, h, pad);
    }

    cairo_destroy(cr);
    cairo_surface_destroy(surf);
    pango_font_description_free(desc);
    g_object_unref(layout);
    cairo_destroy(probe_cr);
    cairo_surface_destroy(probe_s);

    return st == CAIRO_STATUS_SUCCESS ? 0 : 1;
}

static int list_installed_fonts(const char *fonts_dir) {
    load_custom_fonts(fonts_dir);
    FcPattern *pat = FcPatternCreate();
    FcObjectSet *os = FcObjectSetBuild(FC_FAMILY, (char *)0);
    FcFontSet *fs = FcFontList(NULL, pat, os);
    if (fs) {
        for (int i = 0; i < fs->nfont; i++) {
            FcChar8 *fam = NULL;
            if (FcPatternGetString(fs->fonts[i], FC_FAMILY, 0, &fam) == FcResultMatch && fam) {
                printf("%s\n", (const char *)fam);
            }
        }
        FcFontSetDestroy(fs);
    }
    FcObjectSetDestroy(os);
    FcPatternDestroy(pat);
    return 0;
}

int main(int argc, char **argv) {
    if (argc >= 2 && strcmp(argv[1], "--list-fonts") == 0) {
        const char *fdir = argc >= 3 ? argv[2] : "fonts";
        return list_installed_fonts(fdir);
    }
    if (argc < 3) {
        fprintf(stderr, "usage: %s <manifest.txt> <cache_dir> [fonts_dir]\n", argv[0]);
        fprintf(stderr, "       %s --list-fonts [fonts_dir]\n", argv[0]);
        return 2;
    }
    const char *manifest_path = argv[1];
    const char *cache_dir = argv[2];
    const char *fonts_dir = argc >= 4 ? argv[3] : "fonts";

    mkdir(cache_dir, 0755);
    load_custom_fonts(fonts_dir);

    FILE *fp = fopen(manifest_path, "r");
    if (!fp) {
        fprintf(stderr, "error: cannot open manifest: %s\n", manifest_path);
        return 1;
    }
    char metrics_path[1024];
    snprintf(metrics_path, sizeof(metrics_path), "%s/metrics.tsv", cache_dir);
    FILE *metrics = fopen(metrics_path, "w");
    if (!metrics) {
        fclose(fp);
        fprintf(stderr, "error: cannot write metrics: %s\n", metrics_path);
        return 1;
    }

    TextJob job;
    memset(&job, 0, sizeof(job));
    reset_job(&job);

    char *line = NULL;
    size_t cap = 0;
    ssize_t nread;
    int rendered = 0;
    int failed = 0;

    while ((nread = getline(&line, &cap, fp)) != -1) {
        while (nread > 0 && (line[nread - 1] == '\n' || line[nread - 1] == '\r')) {
            line[--nread] = '\0';
        }
        if (strcmp(line, "---") == 0) {
            if (job.key[0] && job.text && job.text[0]) {
                if (render_job(&job, metrics) == 0) rendered++;
                else failed++;
            }
            reset_job(&job);
            continue;
        }
        char *eq = strchr(line, '=');
        if (!eq) continue;
        *eq = '\0';
        const char *k = line;
        const char *v = eq + 1;

        if (strcmp(k, "font_file") == 0 && *v) {
            FcConfigAppFontAddFile(FcConfigGetCurrent(), (const FcChar8 *)v);
        } else if (strcmp(k, "key") == 0) snprintf(job.key, sizeof(job.key), "%s", v);
        else if (strcmp(k, "out") == 0) snprintf(job.out, sizeof(job.out), "%s", v);
        else if (strcmp(k, "font") == 0 && *v) snprintf(job.font, sizeof(job.font), "%s", v);
        else if (strcmp(k, "weight") == 0) job.weight = atoi(v);
        else if (strcmp(k, "style") == 0 && *v) snprintf(job.style, sizeof(job.style), "%s", v);
        else if (strcmp(k, "size") == 0) job.size = atof(v);
        else if (strcmp(k, "letter_spacing") == 0) job.letter_spacing = atof(v);
        else if (strcmp(k, "line_height") == 0) job.line_height = atof(v);
        else if (strcmp(k, "max_width") == 0) job.max_width = atoi(v);
        else if (strcmp(k, "align") == 0 && *v) snprintf(job.align, sizeof(job.align), "%s", v);
        else if (strcmp(k, "color") == 0 && *v) {
            Color c = parse_hex_color(v);
            if (c.valid) job.color = c;
        } else if (strcmp(k, "grad_end") == 0) job.grad_end = parse_hex_color(v);
        else if (strcmp(k, "grad_angle") == 0) job.grad_angle = atof(v);
        else if (strcmp(k, "stroke_color") == 0) job.stroke_color = parse_hex_color(v);
        else if (strcmp(k, "stroke_width") == 0) job.stroke_width = atof(v);
        else if (strcmp(k, "shadow_color") == 0) job.shadow_color = parse_hex_color(v);
        else if (strcmp(k, "shadow_blur") == 0) job.shadow_blur = atoi(v);
        else if (strcmp(k, "shadow_x") == 0) job.shadow_x = atof(v);
        else if (strcmp(k, "shadow_y") == 0) job.shadow_y = atof(v);
        else if (strcmp(k, "text") == 0) {
            free(job.text);
            job.text = unescape_text(v);
        }
    }
    if (job.key[0] && job.text && job.text[0]) {
        if (render_job(&job, metrics) == 0) rendered++;
        else failed++;
    }

    free(job.text);
    free(line);
    fclose(metrics);
    fclose(fp);
    fprintf(stderr, "text_bridge: rendered %d text sprite(s)%s\n", rendered, failed ? " (with errors)" : "");
    return failed ? 1 : 0;
}
