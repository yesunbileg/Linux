// Native, one-shot Wayland clipboard transaction. No key logger or polling daemon.
#include <wayland-client.h>
#include <openssl/evp.h>
#include "ext-data-control-client.h"
#include <algorithm>
#include <chrono>
#include <cerrno>
#include <csignal>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <string>
#include <vector>
#include <filesystem>
#include <memory>
#include <poll.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/wait.h>
#include <sys/stat.h>

using Clock = std::chrono::steady_clock;
using Bytes = std::vector<unsigned char>;
namespace fs = std::filesystem;
static constexpr size_t LIMIT = 128u * 1024u * 1024u;
static volatile sig_atomic_t interrupted = 0;
static void interrupt(int) { interrupted = 1; }
struct Item { std::string mime; Bytes data; };
struct Offer { ext_data_control_offer_v1* ptr; std::vector<std::string> mimes; };
struct Source {
    ext_data_control_source_v1* ptr = nullptr;
    const std::vector<Item>* items = nullptr;
    bool cancelled = false;
    unsigned sends = 0;
    int display_fd = -1;
};
struct Client {
    wl_display* display = nullptr;
    wl_seat* seat = nullptr;
    ext_data_control_manager_v1* manager = nullptr;
    ext_data_control_device_v1* device = nullptr;
    Offer* current = nullptr;
    unsigned seats = 0, generation = 0;
    bool seen = false, finished = false;
    ~Client() { if (display) wl_display_disconnect(display); }
    bool pump(int timeout) {
        if (wl_display_dispatch_pending(display) < 0 || finished) return false;
        int flushed = wl_display_flush(display);
        if (flushed < 0 && errno != EAGAIN) return false;
        pollfd f{wl_display_get_fd(display), short(POLLIN | (flushed < 0 ? POLLOUT : 0)), 0};
        int r = poll(&f, 1, timeout);
        if (r < 0) return errno == EINTR;
        if (f.revents & (POLLERR | POLLHUP | POLLNVAL)) return false;
        if ((f.revents & POLLIN) && wl_display_dispatch(display) < 0) return false;
        if ((f.revents & POLLOUT) && wl_display_flush(display) < 0 && errno != EAGAIN) return false;
        return !finished;
    }
    bool sync(int ms = 1000) {
        bool done = false;
        const wl_callback_listener listener{[](void* p, wl_callback*, uint32_t) {
            *static_cast<bool*>(p) = true;
        }};
        auto* callback = wl_display_sync(display);
        if (!callback) return false;
        wl_callback_add_listener(callback, &listener, &done);
        auto deadline = Clock::now() + std::chrono::milliseconds(ms);
        while (!done && Clock::now() < deadline && pump(20)) {}
        wl_callback_destroy(callback);
        return done && !finished;
    }
    static void drop(Offer* o) { if (o) { ext_data_control_offer_v1_destroy(o->ptr); delete o; } }
    static void mime(void* p, ext_data_control_offer_v1*, const char* name) {
        auto& v = static_cast<Offer*>(p)->mimes;
        if (std::find(v.begin(),v.end(),name)==v.end()) v.emplace_back(name);
    }
    bool connect() {
        display = wl_display_connect(nullptr);
        if (!display) return false;
        const wl_registry_listener rl{
            [](void* p,wl_registry* r,uint32_t name,const char* iface,uint32_t) {
                auto& c=*static_cast<Client*>(p);
                if (!strcmp(iface,"wl_seat")) {
                    ++c.seats;
                    if(!c.seat)c.seat=static_cast<wl_seat*>(wl_registry_bind(r,name,&wl_seat_interface,1));
                }
                if(!strcmp(iface,"ext_data_control_manager_v1")&&!c.manager)
                    c.manager=static_cast<ext_data_control_manager_v1*>(wl_registry_bind(r,name,&ext_data_control_manager_v1_interface,1));
            },
            [](void*,wl_registry*,uint32_t){}
        };
        auto* registry=wl_display_get_registry(display);
        wl_registry_add_listener(registry,&rl,this);
        bool ready=sync();
        wl_registry_destroy(registry);
        if(!ready||!manager||!seat||seats!=1) return false;
        static const ext_data_control_device_v1_listener dl{
            [](void*,ext_data_control_device_v1*,ext_data_control_offer_v1* ptr) {
                auto* o=new Offer{ptr,{}};
                static const ext_data_control_offer_v1_listener ol{mime};
                ext_data_control_offer_v1_add_listener(ptr,&ol,o);
            },
            [](void* p,ext_data_control_device_v1*,ext_data_control_offer_v1* ptr) {
                auto& c=*static_cast<Client*>(p);
                drop(c.current);
                c.current=ptr?static_cast<Offer*>(ext_data_control_offer_v1_get_user_data(ptr)):nullptr;
                ++c.generation;c.seen=true;
            },
            [](void* p,ext_data_control_device_v1*){static_cast<Client*>(p)->finished=true;},
            [](void*,ext_data_control_device_v1*,ext_data_control_offer_v1* ptr){
                if(ptr)drop(static_cast<Offer*>(ext_data_control_offer_v1_get_user_data(ptr)));
            }
        };
        device=ext_data_control_manager_v1_get_data_device(manager,seat);
        ext_data_control_device_v1_add_listener(device,&dl,this);
        return sync()&&seen;
    }
    bool snapshot(std::vector<Item>& items) {
        if(!current)return seen;
        auto mimes=current->mimes;
        if(mimes.empty()||mimes.size()>64)return false;
        const unsigned original=generation;
        const auto deadline=Clock::now()+std::chrono::seconds(5);
        const auto has=[&](const char* name){return std::find(mimes.begin(),mimes.end(),name)!=mimes.end();};
        // X11 clipboard managers advertise conversion targets and SAVE_TARGETS
        // (a clipboard-manager control operation, not a user payload). Only use
        // this compatibility path for an exclusively known text offer with two
        // independently read, identical UTF-8 representations.
        const bool legacyText=has("text/plain;charset=utf-8")&&has("UTF8_STRING")&&
            std::all_of(mimes.begin(),mimes.end(),[](const auto& name){
                return name=="text/plain;charset=utf-8"||name=="UTF8_STRING"||
                       name=="text/plain"||name=="TEXT"||name=="STRING"||
                       name=="COMPOUND_TEXT"||name=="SAVE_TARGETS";
            });
        if(legacyText)std::stable_partition(mimes.begin(),mimes.end(),[](const auto& name){
            return name!="COMPOUND_TEXT"&&name!="SAVE_TARGETS";
        });
        auto verifiedText=[&](){
            const auto a=std::find_if(items.begin(),items.end(),[](const auto& x){return x.mime=="text/plain;charset=utf-8";});
            const auto b=std::find_if(items.begin(),items.end(),[](const auto& x){return x.mime=="UTF8_STRING";});
            return a!=items.end()&&b!=items.end()&&!a->data.empty()&&a->data==b->data;
        };
        size_t total=0;
        for(const auto& name:mimes) {
            if(name.empty()||name.size()>1024||name.find('\n')!=std::string::npos||interrupted||generation!=original)return false;
            const bool verifiedLegacy=legacyText&&verifiedText();
            if(verifiedLegacy&&name=="SAVE_TARGETS"){
                fprintf(stderr,"clipboard: omitted X11 SAVE_TARGETS control target\n");
                continue;
            }
            const bool optionalConversion=verifiedLegacy&&name=="COMPOUND_TEXT";
            const auto receiveDeadline=optionalConversion?
                std::min(deadline,Clock::now()+std::chrono::milliseconds(250)):deadline;
            int fd[2];if(pipe2(fd,O_CLOEXEC|O_NONBLOCK))return false;
            // Only the receiver is nonblocking. A large source must be allowed to block.
            if(fcntl(fd[1],F_SETFL,fcntl(fd[1],F_GETFL)&~O_NONBLOCK)<0){close(fd[0]);close(fd[1]);return false;}
            ext_data_control_offer_v1_receive(current->ptr,name.c_str(),fd[1]);
            close(fd[1]);
            Item item{name,{}};bool ok=false, ioError=false;
            while(Clock::now()<receiveDeadline&&!interrupted&&generation==original) {
                if(!pump(0)){ioError=true;break;}
                unsigned char buf[65536];
                ssize_t got=read(fd[0],buf,sizeof buf);
                if(got==0){ok=true;break;}
                if(got>0){
                    if(size_t(got)>LIMIT-total){ioError=true;break;}
                    item.data.insert(item.data.end(),buf,buf+got);total+=size_t(got);continue;
                }
                if(errno!=EAGAIN&&errno!=EINTR){ioError=true;break;}
                pollfd f{fd[0],POLLIN,0};poll(&f,1,10);
            }
            close(fd[0]);
            if(!ok&&optionalConversion&&item.data.empty()&&!ioError&&!interrupted&&
                generation==original&&Clock::now()>=receiveDeadline&&sync()&&generation==original){
                // Do not fabricate a COMPOUND_TEXT conversion that the original
                // owner never supplied. All readable representations stay exact.
                fprintf(stderr,"clipboard: omitted unresponsive X11 COMPOUND_TEXT conversion\n");
                continue;
            }
            if(!ok||!sync()||generation!=original){
                fprintf(stderr,"clipboard: snapshot failed (target %zu/%zu, timeout=%d)\n",items.size()+1,mimes.size(),Clock::now()>=receiveDeadline);
                return false;
            }
            items.push_back(std::move(item));
        }
        return !interrupted&&generation==original;
    }
    static void send(void* p,ext_data_control_source_v1*,const char* mime,int fd) {
        auto& s=*static_cast<Source*>(p);
        auto it=std::find_if(s.items->begin(),s.items->end(),[&](auto& x){return x.mime==mime;});
        if(it!=s.items->end()){
            pid_t worker=fork();
            if(worker==0){
                close(s.display_fd);
                signal(SIGALRM,SIG_DFL);alarm(10);
                size_t off=0;
                while(off<it->data.size()){
                    ssize_t w=write(fd,it->data.data()+off,it->data.size()-off);
                    if(w<0&&errno==EINTR)continue;
                    if(w<=0)break;
                    off+=size_t(w);
                }
                close(fd);_exit(off==it->data.size()?0:1);
            }
            if(worker>0)++s.sends;
        }
        close(fd);
    }
    bool set(Source& s,const std::vector<Item>& items) {
        if(items.empty()){ext_data_control_device_v1_set_selection(device,nullptr);return sync();}
        s.items=&items;s.display_fd=wl_display_get_fd(display);
        s.ptr=ext_data_control_manager_v1_create_data_source(manager);
        static const ext_data_control_source_v1_listener sl{send,
            [](void* p,ext_data_control_source_v1* ptr){
                auto& src=*static_cast<Source*>(p);src.cancelled=true;
                ext_data_control_source_v1_destroy(ptr);src.ptr=nullptr;
            }};
        ext_data_control_source_v1_add_listener(s.ptr,&sl,&s);
        for(auto& item:items)ext_data_control_source_v1_offer(s.ptr,item.mime.c_str());
        ext_data_control_device_v1_set_selection(device,s.ptr);
        return sync()&&!s.cancelled;
    }
};
static bool load(const char* path,Bytes& data) {
    std::error_code ec;auto size=fs::file_size(path,ec);
    if(ec||size>LIMIT)return false;
    data.resize(size);std::ifstream in(path,std::ios::binary);
    return bool(in.read(reinterpret_cast<char*>(data.data()),data.size()));
}
// Recovery bytes remain private in the runtime directory only if restoration fails.
static bool save_recovery(const std::vector<Item>& items,std::string& path) {
    if(items.empty())return true;
    const char* runtime=getenv("XDG_RUNTIME_DIR");if(!runtime)return false;
    std::string pattern=std::string(runtime)+"/ycc-clipboard-recovery.XXXXXX";
    auto* d=mkdtemp(pattern.data());if(!d)return false;path=d;
    std::ofstream list(path+"/types");
    for(size_t i=0;i<items.size();++i){
        list<<items[i].mime<<'\n';
        std::ofstream f(path+"/"+std::to_string(i),std::ios::binary);
        f.write(reinterpret_cast<const char*>(items[i].data.data()),items[i].data.size());
        f.close();if(!f)return false;
    }
    list.close();return bool(list);
}
static void clear_recovery(const std::string& path) {
    if(!path.empty()){std::error_code ec;fs::remove_all(path,ec);}
}
static bool load_recovery(const char* path,std::vector<Item>& items) {
    std::ifstream list(std::string(path)+"/types");std::string name;size_t total=0;
    while(std::getline(list,name)){
        if(name.empty()||name.size()>1024||items.size()>=64)return false;
        Item item{name,{}};
        auto file=std::string(path)+"/"+std::to_string(items.size());
        if(!load(file.c_str(),item.data)||item.data.size()>LIMIT-total)return false;
        total+=item.data.size();items.push_back(std::move(item));
    }
    return list.eof()&&!items.empty();
}
// Only hashes, never clipboard bytes, enter the history suppression manifest.
static bool save_ignore_manifest(const char* path,const std::vector<Item>& previous,const std::vector<Item>& payload) {
    if(!path||!*path)return true;
    std::ofstream out(path);
    for(const auto* items:{&previous,&payload})for(const auto& item:*items){
        unsigned char digest[EVP_MAX_MD_SIZE];unsigned len=0;
        if(!EVP_Digest(item.data.data(),item.data.size(),digest,&len,EVP_sha256(),nullptr))return false;
        constexpr char hex[]="0123456789abcdef";
        for(unsigned i=0;i<len;i++)out<<hex[digest[i]>>4]<<hex[digest[i]&15];
        out<<'\n';
    }
    out.close();return bool(out);
}
// After a restore the owner must remain available, exactly like wl-copy.
static int detach_owner(Client& c,Source& restored,int status) {
    pid_t pid=fork();
    if(pid<0)return 74;
    if(pid>0)_exit(status); // do not destroy the shared Wayland connection
    setsid();
    int null=open("/dev/null",O_RDWR);
    if(null>=0){dup2(null,0);dup2(null,1);dup2(null,2);if(null>2)close(null);}
    signal(SIGTERM,SIG_DFL);signal(SIGINT,SIG_DFL);signal(SIGHUP,SIG_IGN);
    while(!restored.cancelled&&c.pump(1000)){while(waitpid(-1,nullptr,WNOHANG)>0){}}
    _exit(0);
}
static bool dispatch(Client& c,const char* helper,const char* action,const char* target,Source& temp) {
    pid_t pid=fork();
    if(pid==0){
        close(wl_display_get_fd(c.display));
        setenv("YESKO_HOTKEY_TARGET",target,1);
        execl(helper,helper,"action",action,static_cast<char*>(nullptr));_exit(127);
    }
    if(pid<0)return false;
    int status=0;auto deadline=Clock::now()+std::chrono::seconds(2);
    while(Clock::now()<deadline&&!interrupted&&!temp.cancelled){
        if(waitpid(pid,&status,WNOHANG)==pid)return WIFEXITED(status)&&WEXITSTATUS(status)==0;
        if(!c.pump(10))break;
    }
    kill(pid,SIGTERM);waitpid(pid,&status,0);return false;
}
int main(int argc,char** argv){
    umask(077);signal(SIGPIPE,SIG_IGN);
    // Reap data-transfer workers without affecting the explicitly waited IPC child.
    struct sigaction sa{};sa.sa_handler=interrupt;sigemptyset(&sa.sa_mask);
    sigaction(SIGINT,&sa,nullptr);sigaction(SIGTERM,&sa,nullptr);sigaction(SIGHUP,&sa,nullptr);
    Client c;
    if(!c.connect())return 78; // unsupported before changing anything
    if(argc==2&&!strcmp(argv[1],"--probe"))return 0;
    if(argc==2&&!strcmp(argv[1],"--check-snapshot")){
        std::vector<Item> items;
        if(!c.snapshot(items))return 67;
        fprintf(stderr,"clipboard: snapshot check passed (%zu readable targets)\n",items.size());
        return 0;
    }
    std::vector<Item> previous;
    Source restored;
    if(argc==3&&!strcmp(argv[1],"--restore")){
        if(!load_recovery(argv[2],previous)||!c.set(restored,previous))return 74;
        return detach_owner(c,restored,0);
    }
    if(argc!=6&&argc!=7)return 64;
    Bytes bytes;
    if(!load(argv[1],bytes)){fprintf(stderr,"clipboard: payload read failed\n");return 67;}
    if(!c.snapshot(previous))return 67;
    const unsigned generation=c.generation;
    std::string recovery;
    if(!save_recovery(previous,recovery)){fprintf(stderr,"clipboard: recovery preparation failed\n");clear_recovery(recovery);return 67;}
    std::vector<Item> payload{{argv[2],std::move(bytes)}};
    if(payload[0].mime=="text/plain;charset=utf-8"){
        payload.push_back({"text/plain",payload[0].data});
        payload.push_back({"UTF8_STRING",payload[0].data});
    }
    if(!save_ignore_manifest(argc==7?argv[6]:nullptr,previous,payload)||!c.sync()||c.generation!=generation||interrupted){fprintf(stderr,"clipboard: selection changed or preparation failed\n");clear_recovery(recovery);return 67;}
    Source temp;
    bool offered=c.set(temp,payload);
    int status=68;
    if(offered&&!interrupted){
        // Dispatch only once. A transfer is evidence of a read, not application insertion.
        auto baseline=temp.sends;
        if(dispatch(c,argv[4],argv[3],argv[5],temp)){
            auto start=Clock::now();
            while(!temp.cancelled&&!interrupted&&Clock::now()-start<std::chrono::milliseconds(1500)){
                if(!c.pump(20))break;
                if(Clock::now()-start>=std::chrono::milliseconds(350)&&temp.sends>baseline)break;
            }
            status=temp.sends>baseline?0:70;
        }else status=70;
    }
    // A cancelled source means a newer selection belongs to another client.
    if(!c.sync()){
        if(!recovery.empty())fprintf(stderr,"clipboard recovery: %s\n",recovery.c_str());
        return 74;
    }
    if(temp.cancelled){clear_recovery(recovery);return status==0?70:status;}
    if(!c.set(restored,previous)){
        if(!recovery.empty())fprintf(stderr,"clipboard recovery: %s\n",recovery.c_str());
        return 74;
    }
    if(previous.empty()){clear_recovery(recovery);return status;}
    // Preserve recovery until the replacement owner has successfully forked.
    pid_t owner=fork();
    if(owner<0){
        if(!recovery.empty())fprintf(stderr,"clipboard recovery: %s\n",recovery.c_str());
        return 74;
    }
    if(owner>0){clear_recovery(recovery);_exit(status);}
    setsid();
    int null=open("/dev/null",O_RDWR);
    if(null>=0){dup2(null,0);dup2(null,1);dup2(null,2);if(null>2)close(null);}
    signal(SIGTERM,SIG_DFL);signal(SIGINT,SIG_DFL);signal(SIGHUP,SIG_IGN);
    // Explicit waitpid reaps completed transfer writers, never the IPC child.
    while(!restored.cancelled&&c.pump(1000)){while(waitpid(-1,nullptr,WNOHANG)>0){}}
    _exit(0);
}
