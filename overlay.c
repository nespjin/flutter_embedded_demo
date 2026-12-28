#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <unistd.h>
#include <sys/ioctl.h>
#include <string.h>

// DRM_IOCTL_MODE_SETPLANE, Linux DRM UAPI.
struct plane {
    uint32_t plane_id, crtc_id, fb_id, flags;
    int32_t x, y;
    uint32_t w, h, src_x, src_y, src_h, src_w;
};

int main(int argc,char **argv) {
    FILE *file=fopen("/sys/kernel/debug/dri/0/framebuffer","r");
    if(!file)return 1;
    char line[256];
    unsigned id=0, fb=0;
    while(fgets(line,sizeof line,file)) {
        if(sscanf(line,"framebuffer[%u]",&id)==1) continue;
        if(strstr(line,"allocated by = [fbcon]")) fb=id;
    }
    fclose(file);
    if(!fb)return 2;
    int fd=open("/dev/dri/card0",O_RDWR);
    if(fd<0){perror("card0");return 3;}
    struct plane p={.plane_id=74};
    if(argc==1){
        p.crtc_id=73; p.fb_id=fb;
        p.w=720; p.h=1280; p.src_w=p.w<<16; p.src_h=p.h<<16;
    }
    if(ioctl(fd,_IOWR('d',0xB7,struct plane),&p)<0){perror("SETPLANE");return 4;}
    close(fd);
    return 0;
}
