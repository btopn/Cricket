// Replay the same float PCM through both TinyASR APIs, in isolated processes.
#include "tinyasr.h"
#include <libproc.h>
#include <chrono>
#include <fstream>
#include <iostream>
#include <sys/resource.h>
#include <vector>
#include <unistd.h>
using namespace std;
using Clock = chrono::steady_clock;
int main(int argc, char **argv) {
  if (argc != 2) return 1;
  bool live = string(argv[1]) == "live";
  char err[512] = {};
  auto m = tinyasr_load_file("dist/Cricket.app/Contents/Resources/en-ru-uk.tzf",
      "dist/Cricket.app/Contents/Resources/silero_vad.onnx",err,sizeof err);
  if (!m) { cerr << err; return 1; }
  tinyasr_set_threads(m,4);
  string id;
  while (cin >> id) {
    ifstream f(".build/bench/pcm/"+id,ios::binary|ios::ate);
    if (!f || f.tellg() <= 0) return 2;
    vector<float> pcm(size_t(f.tellg())/sizeof(float));
    f.seekg(0);
    if (!f.read(reinterpret_cast<char*>(pcm.data()),pcm.size()*sizeof(float))) return 3;
    auto start = Clock::now();
    auto s = live ? tinyasr_session_new(m,"en",nullptr,4,0,err,sizeof err) : nullptr;
    auto b = live ? nullptr : tinyasr_file_new(m,"en",4,err,sizeof err);
    if (!s && !b) { cerr << err; return 4; }
    auto emit = [&](size_t n, const char *events) {
      if (events && string(events)!="[]") cout << id << '\t' << n << '\t' << events << '\n';
    };
    size_t step = live ? 1600 : 16000;
    for (size_t i=0; i<pcm.size(); i+=step) {
      size_t n = min(step,pcm.size()-i);
      if (s) emit(i+n,tinyasr_session_push(s,&pcm[i],n));
      else {
        tinyasr_file_push(b,&pcm[i],n);
        while (auto words = tinyasr_file_next(b)) emit(i+n,words);
      }
    }
    auto stop = Clock::now();
    if (s) {
      emit(0,tinyasr_session_finish(s));
      tinyasr_session_free(s);
    } else {
      tinyasr_file_finish(b);
      while (auto words = tinyasr_file_next(b)) emit(0,words);
      tinyasr_file_free(b);
    }
    auto end = Clock::now();
    rusage_info_v4 usage{};
    if (proc_pid_rusage(getpid(), RUSAGE_INFO_V4, (rusage_info_t*)&usage)) return 5;
    cout << id << "\t-1\t[" << chrono::duration<double,milli>(end-start).count()
         << "," << chrono::duration<double,milli>(end-stop).count()
         << "," << usage.ri_lifetime_max_phys_footprint << "]\n";
  }
  tinyasr_free(m);
}
