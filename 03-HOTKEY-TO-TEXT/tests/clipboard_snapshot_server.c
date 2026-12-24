/* Private Wayland server: reproducible X11 bridge offers, never the user's seat. */
#include <wayland-server.h>
#include "server.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static const char *mode;
static int is(const char *s) { return strcmp(mode,s)==0; }
static void destroy(struct wl_client *c,struct wl_resource *r){(void)c;wl_resource_destroy(r);}
static void receive(struct wl_client *c,struct wl_resource *r,const char *mime,int32_t fd){
    (void)c;(void)r;
    if(!strcmp(mime,"SAVE_TARGETS")&&!is("healthy")&&!is("rich-good")&&!is("rich"))return; // leave writer open
    if(!strcmp(mime,"COMPOUND_TEXT")&&!is("healthy")&&!is("rich-good")&&!is("rich")){
        if(is("partial") && write(fd,"partial",7)!=7)abort();
        return; // stalled conversion
    }
    if(!strcmp(mime,"text/html")&&is("rich"))return;
    const char *payload="test utf8 bytes";
    if(!strcmp(mime,"UTF8_STRING")&&is("mismatch"))payload="different";
    if(!strcmp(mime,"COMPOUND_TEXT"))payload="compound bytes";
    if(!strcmp(mime,"text/html"))payload="<b>test</b>";
    if(write(fd,payload,strlen(payload))!=(ssize_t)strlen(payload))abort();
    close(fd);
}
static const struct ext_data_control_offer_v1_interface offer_impl={.receive=receive,.destroy=destroy};
static void unexpected_set(struct wl_client *c,struct wl_resource *r,struct wl_resource *s){
    (void)c;(void)s;wl_resource_post_error(r,0,"snapshot must not mutate selection");
}
static const struct ext_data_control_device_v1_interface device_impl={.set_selection=unexpected_set,.destroy=destroy,.set_primary_selection=unexpected_set};
static void get_device(struct wl_client *c,struct wl_resource *r,uint32_t id,struct wl_resource *seat){
    (void)r;(void)seat;
    struct wl_resource *dev=wl_resource_create(c,&ext_data_control_device_v1_interface,1,id);
    struct wl_resource *offer=wl_resource_create(c,&ext_data_control_offer_v1_interface,1,0);
    if(!dev||!offer)abort();
    wl_resource_set_implementation(dev,&device_impl,NULL,NULL);
    wl_resource_set_implementation(offer,&offer_impl,NULL,NULL);
    ext_data_control_device_v1_send_data_offer(dev,offer);
    const char *types[]={"text/plain;charset=utf-8","UTF8_STRING","COMPOUND_TEXT","TEXT","text/plain","STRING","SAVE_TARGETS"};
    for(size_t i=0;i<sizeof(types)/sizeof(types[0]);++i)ext_data_control_offer_v1_send_offer(offer,types[i]);
    if(is("rich")||is("rich-good"))ext_data_control_offer_v1_send_offer(offer,"text/html");
    ext_data_control_device_v1_send_selection(dev,offer);
}
static void unexpected_source(struct wl_client *c,struct wl_resource *r,uint32_t id){
    (void)c;(void)id;wl_resource_post_error(r,0,"snapshot must not create a source");
}
static const struct ext_data_control_manager_v1_interface manager_impl={.create_data_source=unexpected_source,.get_data_device=get_device,.destroy=destroy};
static void bind_manager(struct wl_client *c,void *data,uint32_t version,uint32_t id){
    (void)data;(void)version;
    struct wl_resource *r=wl_resource_create(c,&ext_data_control_manager_v1_interface,1,id);
    if(!r)abort();
    wl_resource_set_implementation(r,&manager_impl,NULL,NULL);
}
static void bind_seat(struct wl_client *c,void *data,uint32_t version,uint32_t id){
    (void)data;(void)version;
    struct wl_resource *r=wl_resource_create(c,&wl_seat_interface,1,id);
    if(!r)abort();
    wl_resource_set_implementation(r,NULL,NULL,NULL);
}
int main(int argc,char **argv){
    if(argc!=2)return 2;
    mode=argv[1];
    struct wl_display *d=wl_display_create();
    if(!d||!wl_global_create(d,&wl_seat_interface,1,NULL,bind_seat)
       ||!wl_global_create(d,&ext_data_control_manager_v1_interface,1,NULL,bind_manager)
       ||wl_display_add_socket(d,"fixture"))return 3;
    puts("ready");fflush(stdout);
    wl_display_run(d);
    wl_display_destroy(d);
    return 0;
}
