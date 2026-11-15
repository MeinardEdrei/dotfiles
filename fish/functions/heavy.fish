function heavy --description "Run a command with limited CPU and memory so the desktop stays responsive"
    # Usage: heavy ffmpeg -i in.mp4 out.mov
    # Defaults: about half of 12 cores, lowest priority, idle disk priority, memory capped.
    # Override per run:  HEAVY_CPU=400 HEAVY_MEM=4G heavy ffmpeg ...
    set -l cpu 600
    set -l mem_high 6G
    set -l mem_max 8G
    set -q HEAVY_CPU; and set cpu $HEAVY_CPU
    set -q HEAVY_MEM; and set mem_high $HEAVY_MEM
    set -q HEAVY_MEM_MAX; and set mem_max $HEAVY_MEM_MAX
    if test (count $argv) -eq 0
        echo "usage: heavy COMMAND [ARGS...]   (CPU cap $cpu%, memory $mem_high soft / $mem_max hard)"
        return 1
    end
    systemd-run --user --scope --quiet \
        -p CPUQuota=$cpu% -p MemoryHigh=$mem_high -p MemoryMax=$mem_max \
        nice -n 19 ionice -c3 $argv
end
