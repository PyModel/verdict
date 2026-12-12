#define ggml_metal_synchronize synchronize_actual_buffers
#include "ggml-metal-context.m"
#undef ggml_metal_synchronize

@interface FailedBuffer : NSObject
@property(nonatomic) NSInteger failure;
@end

@implementation FailedBuffer
- (MTLCommandBufferStatus)status {
    return MTLCommandBufferStatusError;
}
- (NSError *)error {
    return [NSError errorWithDomain:MTLCommandBufferErrorDomain code:self.failure userInfo:nil];
}
@end

void ggml_metal_synchronize(ggml_metal_t ctx);

void ggml_metal_synchronize(ggml_metal_t ctx) {
    const char * path = getenv("VERDICT_METAL_FAULT");
    if (path && ctx->cmd_buf_last && ctx->gf) {
        FILE * fault = fopen(path, "r");
        if (fault) {
            int code = fgetc(fault);
            fclose(fault);
            FailedBuffer * buffer = [FailedBuffer new];
            buffer.failure = code == '8' ? MTLCommandBufferErrorOutOfMemory : MTLCommandBufferErrorTimeout;
            [ctx->cmd_bufs_ext addObject:buffer];
        }
    }
    synchronize_actual_buffers(ctx);
}
