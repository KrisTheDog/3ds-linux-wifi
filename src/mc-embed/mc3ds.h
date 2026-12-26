/* Force-included into every mc compilation unit.
   Compile-time install paths are redirected to the runtime extraction dir. */
#ifndef MC3DS_H
#define MC3DS_H

#define MC3DS_TOKEN "/__MC3DS_ROOT__"

const char *mc3ds_fix (const char *path);

#ifdef MC3DS_DATADIR
#define DATADIR mc3ds_fix (MC3DS_DATADIR)
#endif
#ifdef MC3DS_SYSCONFDIR
#define SYSCONFDIR mc3ds_fix (MC3DS_SYSCONFDIR)
#endif
#ifdef MC3DS_LIBEXECDIR
#define LIBEXECDIR mc3ds_fix (MC3DS_LIBEXECDIR)
#endif
#ifdef MC3DS_EXTHELPERSDIR
#define EXTHELPERSDIR mc3ds_fix (MC3DS_EXTHELPERSDIR)
#endif

#endif
