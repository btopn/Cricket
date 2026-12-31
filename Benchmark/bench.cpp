// Run each model in a fresh process. Darwin counters include the process high-water mark.
#include <mach/mach.h>
#include <malloc/malloc.h>
#include <chrono>
#include <algorithm>
#include <fstream>
#include <iostream>
#include <string>
#include <vector>
#include <unistd.h>
#include "tinyasr.h"
#ifndef TINY_ONLY
#include "whisper.h"
#endif
using namespace std;
using Clock = chrono::steady_clock;

double ms(Clock::time_point t) {
    return chrono::duration<double,milli>(Clock::now()-t).count();
}
void measure(const string& phase, double time, const string& text = "") {
    task_vm_info_data_t info{};
    mach_msg_type_number_t size = TASK_VM_INFO_COUNT;
    if (task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&info, &size)!=KERN_SUCCESS ||
        size < TASK_VM_INFO_REV3_COUNT) exit(10);
    cout << phase << '\t' << time << '\t' << info.phys_footprint << '\t'
         << info.ledger_phys_footprint_peak << '\t' << info.resident_size << '\t'
         << info.resident_size_peak << '\t' << text << endl;
}

int main(int argc, char** argv) {
    if(argc!=5) return 1;
    string model = argv[1], device = argv[2];
    int threads=stoi(argv[3]), beam=stoi(argv[4]);
    tinyasr_models* engine = nullptr;
    char error[512]={};
    measure("start",0);
    auto begin=Clock::now();
    if(model=="asr") {
        engine=tinyasr_load_file("../en-ru-uk.tzf","../silero_vad.onnx",error,sizeof error);
        if(!engine) {cerr<<error;return 2;}
        tinyasr_set_threads(engine, threads);
    }
#ifndef TINY_ONLY
    whisper_context *w=nullptr;
    if(!engine) {
        auto c=whisper_context_default_params();
        c.use_gpu=device=="metal";
        c.flash_attn=true;
        w=whisper_init_from_file_with_params((model+".bin").c_str(),c);
        if(!w) return 3;
    }
#endif
    measure("loaded",ms(begin));
    string id;
    while(getline(cin,id)) {
        ifstream f("pcm/"+id,ios::binary|ios::ate);
        if(!f || f.tellg()<=0) return 4;
        vector<float> data(size_t(f.tellg())/4);
        f.seekg(0);
        f.read((char*)data.data(),data.size()*4);
        string text;
        begin=Clock::now();
        if(engine) {
            auto file=tinyasr_file_new(engine,"en",beam,error,sizeof error);
            if(!file) return 5;
            tinyasr_file_set_context(file,"Cricket, TinyASR",nullptr,nullptr,0);
            auto drain=[&]() {while(auto out=tinyasr_file_next(file)){text+=out;text+=" ";}};
            for(size_t offset=0;offset<data.size();offset+=16000) {
                tinyasr_file_push(file,data.data()+offset,min(size_t(16000),data.size()-offset));
                drain();
            }
            tinyasr_file_finish(file);
            drain();
            tinyasr_file_free(file);
        }
#ifndef TINY_ONLY
        else {
            auto p=whisper_full_default_params(WHISPER_SAMPLING_GREEDY);
            p.print_realtime=p.print_progress=p.print_timestamps=p.print_special=false;
            p.n_threads=threads;
            p.language="en";
            p.no_context=true;
            p.no_timestamps=true;
            p.temperature_inc=0;
            p.greedy.best_of=1;
            if(whisper_full(w,p,data.data(),int(data.size()))!=0) return 6;
            for(int i=0;i<whisper_full_n_segments(w);++i) text+=whisper_full_get_segment_text(w,i);
            replace(text.begin(),text.end(),'\n',' ');
        }
#endif
        measure(id,ms(begin),text);
    }
    sleep(2);
    measure("idle",0);
    if(engine) tinyasr_free(engine);
#ifndef TINY_ONLY
    if(w) whisper_free(w);
#endif
    sleep(1);
    measure("freed",0);
    malloc_zone_pressure_relief(nullptr,0);
    measure("relief",0);
}
