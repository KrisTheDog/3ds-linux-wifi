/* Self-extracting support data for a single-file static mc.
   The mc data tree (skins, syntax, help, ext.d, extfs.d, ...) is stored
   zlib-compressed in the binary and unpacked once into a cache directory. */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <ftw.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>
#include <zlib.h>

#define MC3DS_TOKEN "/__MC3DS_ROOT__"
#define TOKEN_LEN (sizeof (MC3DS_TOKEN) - 1)

extern const unsigned char mc3ds_blob[];
extern const unsigned int mc3ds_blob_len;
extern const unsigned int mc3ds_blob_raw_len;
extern const char mc3ds_blob_id[];

static char *root_dir;  /* NULL = not resolved yet, "" = unavailable */

static int
mkdir_p (char *path, mode_t mode)
{
    char *p;

    for (p = path + 1; *p != '\0'; p++)
        if (*p == '/')
        {
            *p = '\0';
            if (mkdir (path, 0755) != 0 && errno != EEXIST)
            {
                *p = '/';
                return -1;
            }
            *p = '/';
        }
    if (mkdir (path, mode) != 0 && errno != EEXIST)
        return -1;
    return 0;
}

static int
write_all (int fd, const void *buf, size_t len)
{
    const char *b = buf;

    while (len > 0)
    {
        ssize_t n = write (fd, b, len);
        if (n < 0)
        {
            if (errno == EINTR)
                continue;
            return -1;
        }
        b += n;
        len -= (size_t) n;
    }
    return 0;
}

/* Write file data, replacing every occurrence of the placeholder prefix with the real root */
static int
write_fixed (int fd, const char *data, size_t len, const char *root)
{
    size_t rlen = strlen (root);

    while (len > 0)
    {
        const char *hit = memmem (data, len, MC3DS_TOKEN, TOKEN_LEN);
        size_t chunk = hit != NULL ? (size_t) (hit - data) : len;

        if (write_all (fd, data, chunk) != 0)
            return -1;
        if (hit == NULL)
            break;
        if (write_all (fd, root, rlen) != 0)
            return -1;
        data = hit + TOKEN_LEN;
        len -= chunk + TOKEN_LEN;
    }
    return 0;
}

static uint32_t
rd32 (const unsigned char **p)
{
    const unsigned char *q = *p;
    *p += 4;
    return (uint32_t) q[0] | ((uint32_t) q[1] << 8) | ((uint32_t) q[2] << 16) | ((uint32_t) q[3] << 24);
}

static int
rm_cb (const char *path, const struct stat *sb, int flag, struct FTW *ftw)
{
    (void) sb;
    (void) flag;
    (void) ftw;
    return remove (path);
}

/* Unpack into tmpdir; paths inside files refer to final_root */
static int
extract (const char *tmpdir, const char *final_root)
{
    unsigned char *raw;
    uLongf raw_len = mc3ds_blob_raw_len;
    const unsigned char *p, *end;
    int ret = -1;

    raw = malloc (raw_len);
    if (raw == NULL)
        return -1;
    if (uncompress (raw, &raw_len, mc3ds_blob, mc3ds_blob_len) != Z_OK)
        goto out;

    p = raw;
    end = raw + raw_len;
    while (p < end && *p != 0)
    {
        char type = (char) *p++;
        uint32_t mode = rd32 (&p);
        uint32_t plen = rd32 (&p);
        const char *name = (const char *) p;
        const char *data;
        uint32_t dlen;
        char *path;

        p += plen;
        dlen = rd32 (&p);
        data = (const char *) p;
        p += dlen;

        path = malloc (strlen (tmpdir) + plen + 2);
        if (path == NULL)
            goto out;
        sprintf (path, "%s/%.*s", tmpdir, (int) plen, name);

        if (type == 'd')
        {
            if (mkdir_p (path, mode) != 0)
            {
                free (path);
                goto out;
            }
        }
        else if (type == 'l')
        {
            char *target = strndup (data, dlen);
            if (target == NULL || symlink (target, path) != 0)
            {
                free (target);
                free (path);
                goto out;
            }
            free (target);
        }
        else
        {
            int fd = open (path, O_WRONLY | O_CREAT | O_TRUNC, mode);
            if (fd < 0 || write_fixed (fd, data, dlen, final_root) != 0)
            {
                if (fd >= 0)
                    close (fd);
                free (path);
                goto out;
            }
            close (fd);
        }
        free (path);
    }
    ret = 0;

  out:
    free (raw);
    return ret;
}

static int
try_root (const char *base)
{
    char *root, *tmp, *stamp;
    struct stat st;
    int ok = 0;

    if (base == NULL || *base == '\0')
        return 0;

    root = malloc (strlen (base) + strlen (mc3ds_blob_id) + 16);
    sprintf (root, "%s/mc-static-%s", base, mc3ds_blob_id);
    stamp = malloc (strlen (root) + 16);
    sprintf (stamp, "%s/.complete", root);

    if (stat (stamp, &st) == 0)
    {
        root_dir = root;
        free (stamp);
        return 1;
    }

    tmp = malloc (strlen (root) + 32);
    sprintf (tmp, "%s.tmp.%ld", root, (long) getpid ());
    {
        char *b = strdup (base);
        int r = mkdir_p (b, 0700);
        free (b);
        if (r != 0)
            goto done;
    }
    nftw (tmp, rm_cb, 16, FTW_DEPTH | FTW_PHYS);
    if (mkdir (tmp, 0755) != 0)
        goto done;

    if (extract (tmp, root) == 0)
    {
        char *tstamp = malloc (strlen (tmp) + 16);
        int fd;

        sprintf (tstamp, "%s/.complete", tmp);
        fd = open (tstamp, O_WRONLY | O_CREAT, 0644);
        if (fd >= 0)
            close (fd);
        free (tstamp);

        /* a stale incomplete dir may block the rename */
        if (stat (root, &st) == 0 && stat (stamp, &st) != 0)
            nftw (root, rm_cb, 16, FTW_DEPTH | FTW_PHYS);

        if (rename (tmp, root) == 0 || stat (stamp, &st) == 0)
            ok = 1;
    }
    nftw (tmp, rm_cb, 16, FTW_DEPTH | FTW_PHYS);

  done:
    free (tmp);
    free (stamp);
    if (ok)
        root_dir = root;
    else
        free (root);
    return ok;
}

static void
resolve_root (void)
{
    const char *env;
    char buf[4096];

    root_dir = (char *) "";

    env = getenv ("MC3DS_CACHE");
    if (env != NULL && try_root (env))
        return;

    env = getenv ("XDG_CACHE_HOME");
    if (env != NULL && *env == '/' && try_root (env))
        return;

    env = getenv ("HOME");
    if (env != NULL && *env == '/')
    {
        snprintf (buf, sizeof (buf), "%s/.cache", env);
        if (try_root (buf))
            return;
    }

    snprintf (buf, sizeof (buf), "/tmp/mc-static-%ld", (long) getuid ());
    if (try_root (buf))
        return;

    fprintf (stderr, "mc: warning: could not unpack support files, running without them\n");
}

const char *
mc3ds_fix (const char *path)
{
    char *res;

    if (root_dir == NULL)
        resolve_root ();
    if (*root_dir == '\0' || strncmp (path, MC3DS_TOKEN, TOKEN_LEN) != 0)
        return path;

    /* called a handful of times at startup; small leak is fine */
    res = malloc (strlen (root_dir) + strlen (path) - TOKEN_LEN + 1);
    if (res == NULL)
        return path;
    strcpy (res, root_dir);
    strcat (res, path + TOKEN_LEN);
    return res;
}
