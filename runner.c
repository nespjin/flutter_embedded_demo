#include "embedder.h"
#include <sys/mman.h>
#include <sys/statvfs.h>
#include <linux/fb.h>
#include <sys/ioctl.h>
#include <fcntl.h>
#include <unistd.h>
#include <stdio.h>
#include <string.h>

static unsigned char *pixels;
static struct fb_var_screeninfo mode;
static struct fb_fix_screeninfo info;

long disk_bytes(int data, int used) {
    struct statvfs s;
    if (statvfs(data ? "/userdata" : "/", &s)) return -1;
    return (used==2 ? s.f_bavail : s.f_blocks - (used ? s.f_bfree : 0)) * s.f_frsize;
}

static bool present(void *ctx,const void *src,size_t stride,size_t height) {
    if(height != mode.yres || stride < mode.xres*4) return false;
    for(size_t y=0;y<height;y++)
        memcpy(pixels+y*info.line_length,(const char*)src+y*stride,mode.xres*4);
    return true;
}

int main(void) {
    int fd=open("/dev/fb0",O_RDWR);
    if(fd<0 || ioctl(fd,FBIOGET_VSCREENINFO,&mode) || ioctl(fd,FBIOGET_FSCREENINFO,&info)) {
        perror("fb0"); return 1;
    }
    if(mode.bits_per_pixel!=32 || mode.red.offset!=16 || mode.xoffset || mode.yoffset ||
       info.line_length*mode.yres>info.smem_len) return 2;
    pixels=mmap(NULL,info.smem_len,PROT_READ|PROT_WRITE,MAP_SHARED,fd,0);
    if(pixels==MAP_FAILED) return 3;
    FlutterRendererConfig cfg={.type=kSoftware,.software={
        .struct_size=sizeof(FlutterSoftwareRendererConfig),.surface_present_callback=present}};
    const char *args[]={"monitor","--disable-vm-service"};
    FlutterProjectArgs project={.struct_size=sizeof(project),.assets_path=".",
        .icu_data_path="icudtl.dat",.command_line_argc=2,.command_line_argv=args};
    FlutterEngine engine;
    if(FlutterEngineRun(FLUTTER_ENGINE_VERSION,&cfg,&project,NULL,&engine)!=kSuccess) return 4;
    FlutterWindowMetricsEvent metrics={.struct_size=sizeof(metrics),
        .width=mode.xres,.height=mode.yres,.pixel_ratio=1};
    if(FlutterEngineSendWindowMetricsEvent(engine,&metrics)!=kSuccess) return 5;
    for(;;) pause();
}

#include <linux/input.h>

// Only capture touch while our framebuffer is visible on the overlay.
static int keys = -1, touch = -1, slot, x, y, pressed, was_pressed;
#include <time.h>
#define BRIGHTNESS "/sys/class/backlight/backlight/brightness"
static int active, normal_level=255;
static time_t last_input;

static time_t seconds_now(void){
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC,&ts);
    return ts.tv_sec;
}

// The board uses 5 for idle dimming. Remember any higher user setting.
static int backlight(int bright){
    int level;
    FILE *f=fopen(BRIGHTNESS,"r");
    if(!f) return 0;
    int ok=fscanf(f,"%d",&level);
    fclose(f);
    if(ok!=1) return 0;
    if(level>5) normal_level=level;
    int target=bright?normal_level:5;
    if(level==target || (!bright && level<5)) return 0;
    f=fopen(BRIGHTNESS,"w");
    if(!f) return 0;
    fprintf(f,"%d\n",target);
    return fclose(f)==0 && bright;
}

static int wake_on_input(void){
    last_input=seconds_now();
    return backlight(1);
}

void sync_touch(void) {
    FILE *state=fopen("/sys/kernel/debug/dri/0/state","r");
    int overlay=0,visible=0;
    char line[256];
    if(state){
        while(fgets(line,sizeof line,state)){
            if(!strncmp(line,"plane[",6)) overlay=!strncmp(line,"plane[74]",9);
            if(overlay && strstr(line,"allocated by = [fbcon]")) visible=1;
        }
        fclose(state);
    }
    if(visible){
        if(!active || pressed) last_input=seconds_now();
        backlight(seconds_now()-last_input<60);
    }else if(active){
        backlight(1);
    }
    active=visible;
    if(!visible && keys>=0){
        close(keys);
        keys=-1;
    }else if(visible && keys<0){
        keys=open("/dev/input/event2",O_RDONLY|O_NONBLOCK);
        char name[64]={0};
        if(keys>=0 && (ioctl(keys,EVIOCGNAME(sizeof name),name)<0 ||
           strcmp(name,"gpio-keys") || ioctl(keys,EVIOCGRAB,1)<0)){
            fprintf(stderr,"Cannot capture GPIO keys\n");
            close(keys);
            keys=-1;
        }
    }
    if(!visible && touch>=0){
        close(touch);
        touch=-1;
        pressed=was_pressed=slot=0;
    }else if(visible && touch<0){
        touch=open("/dev/input/event1",O_RDONLY|O_NONBLOCK);
        if(touch>=0 && ioctl(touch,EVIOCGRAB,1)<0){
            perror("touch grab");
            close(touch);
            touch=-1;
        }
    }
}

// Return one contact transition at a time, packed as phase, X and Y.
int next_touch(void){
    struct input_event e;
    while(touch>=0 && read(touch,&e,sizeof e)==sizeof e){
        if(e.type==EV_ABS){
            if(e.code==ABS_MT_SLOT) slot=e.value;
            if(slot!=0) continue;
            if(e.code==ABS_MT_POSITION_X) x=e.value;
            if(e.code==ABS_MT_POSITION_Y) y=e.value;
            if(e.code==ABS_MT_TRACKING_ID) pressed=e.value>=0;
        }else if(e.type==EV_SYN && e.code==SYN_REPORT && pressed!=was_pressed){
            was_pressed=pressed;
            if(pressed && wake_on_input()) return 3<<24;
            return ((pressed?1:2)<<24) | (x<<12) | y;
        }
    }
    return 0;
}



// Ignore key releases and the kernel's 80 ms auto-repeat.
int next_key(void){
    struct input_event e;
    while(keys>=0 && read(keys,&e,sizeof e)==sizeof e){
        if(e.type==EV_KEY && e.value==1 && !wake_on_input()) return e.code;
    }
    return 0;
}

