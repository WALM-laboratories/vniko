    .section .rodata
    .align 4
    .global psp_walm_data
psp_walm_data:
    .incbin "walm.bin"
    .global psp_walm_data_end
psp_walm_data_end:

    .align 6
    .global psp_walm_audio
psp_walm_audio:
    .incbin "walm.pcm"
    .global psp_walm_audio_end
psp_walm_audio_end:
