#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CoreGraphics.h>
#include <ImageIO/ImageIO.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum { W = 128, H = 256, N = W * H };
static unsigned char a[N], b[N];

static int sample(const char *path, unsigned char *dst) {
    CFURLRef url = CFURLCreateFromFileSystemRepresentation(NULL,
        (const UInt8 *)path, (CFIndex)strlen(path), false);
    if (!url) return 0;
    CGImageSourceRef src = CGImageSourceCreateWithURL(url, NULL);
    CFRelease(url);
    if (!src) return 0;
    CGImageRef image = CGImageSourceCreateImageAtIndex(src, 0, NULL);
    CFRelease(src);
    if (!image) return 0;
    size_t w = CGImageGetWidth(image), h = CGImageGetHeight(image);
    CGColorSpaceRef gray = CGColorSpaceCreateDeviceGray();
    CGContextRef ctx = CGBitmapContextCreate(dst, W, H, 8, W, gray, kCGImageAlphaNone);
    CGColorSpaceRelease(gray);
    if (!ctx) { CGImageRelease(image); return 0; }
    CGContextDrawImage(ctx, CGRectMake(0, 0, W, H), image);
    CGContextRelease(ctx);
    CGImageRelease(image);
    double sum = 0, squares = 0;
    for (size_t i = 0; i < N; ++i) {
        sum += dst[i];
        squares += dst[i] * dst[i];
    }
    double mean = sum / N, variance = squares / N - mean * mean;
    printf("%s %zux%zu mean %.1f variance %.1f\n", path, w, h, mean, variance);
    return w >= 320 && h > w && variance > 24;
}

int main(int argc, char **argv) {
    if (argc < 2 || argc > 3 || !sample(argv[1], a)) return 1;
    if (argc == 2) return 0;
    if (!sample(argv[2], b)) return 1;
    int changed = 0;
    for (size_t i = 0; i < N; ++i) changed += abs(a[i] - b[i]) > 16;
    printf("Changed pixels in reduced frames: %.1f%%\n", changed * 100.0 / N);
    return changed < N / 10;
}
