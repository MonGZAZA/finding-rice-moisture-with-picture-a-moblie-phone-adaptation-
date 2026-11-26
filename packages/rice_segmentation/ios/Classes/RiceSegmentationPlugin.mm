#import "RiceSegmentationPlugin.h"
#import <CommonCrypto/CommonDigest.h>
#import <LibTorch-Lite.h>
#include <memory>
#include <stdexcept>
#include <cmath>

@implementation RiceSegmentationPlugin {
    NSObject<FlutterPluginRegistrar> *_registrar;
    dispatch_queue_t _worker;
    std::unique_ptr<torch::jit::mobile::Module> _module;
    NSString *_loadedHash;
}

+ (void)registerWithRegistrar:(NSObject<FlutterPluginRegistrar> *)registrar {
    FlutterMethodChannel *channel = [FlutterMethodChannel methodChannelWithName:@"moisturemate/rice_segmentation" binaryMessenger:registrar.messenger];
    RiceSegmentationPlugin *instance = [[RiceSegmentationPlugin alloc] init];
    instance->_registrar = registrar;
    instance->_worker = dispatch_queue_create("moisturemate.segmentation", DISPATCH_QUEUE_SERIAL);
    [registrar addMethodCallDelegate:instance channel:channel];
}

static void ValidateOutput(const at::Tensor &output) {
    if (output.dim() != 4 || output.size(0) != 1 || output.size(1) != 1 || output.size(2) != 256 || output.size(3) != 256 || output.scalar_type() != at::kFloat) {
        throw std::runtime_error("Expected float32 [1,1,256,256] output");
    }
    auto flat = output.contiguous();
    const float *data = flat.data_ptr<float>();
    for (int i = 0; i < 256 * 256; i++) {
        if (!std::isfinite(data[i])) throw std::runtime_error("Non-finite model output");
    }
}

- (void)handleMethodCall:(FlutterMethodCall *)call result:(FlutterResult)result {
    if (![call.method isEqualToString:@"initialize"] && ![call.method isEqualToString:@"predict"]) {
        result(FlutterMethodNotImplemented);
        return;
    }
    dispatch_async(_worker, ^{
        @autoreleasepool {
            try {
                c10::InferenceMode guard;
                if ([call.method isEqualToString:@"initialize"]) {
                    NSString *asset = call.arguments[@"asset"];
                    NSString *hash = call.arguments[@"sha256"];
                    NSNumber *bytes = call.arguments[@"bytes"];
                    if (![asset isKindOfClass:NSString.class] || ![hash isKindOfClass:NSString.class] || ![bytes isKindOfClass:NSNumber.class]) throw std::runtime_error("Invalid model identity");
                    if (!self->_module || ![self->_loadedHash isEqualToString:hash]) {
                        NSString *key = [self->_registrar lookupKeyForAsset:asset];
                        NSString *path = [NSBundle.mainBundle pathForResource:key ofType:nil];
                        if (!path) throw std::runtime_error("Model asset is missing");
                        NSData *data = [NSData dataWithContentsOfFile:path options:NSDataReadingMappedIfSafe error:nil];
                        if (!data || data.length != bytes.unsignedLongLongValue) throw std::runtime_error("Model size mismatch; retrieve Git LFS weights before building");
                        unsigned char digest[CC_SHA256_DIGEST_LENGTH];
                        CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
                        NSMutableString *actualHash = [NSMutableString string];
                        for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) [actualHash appendFormat:@"%02x", digest[i]];
                        if (![actualHash isEqualToString:hash]) throw std::runtime_error("Model asset checksum mismatch");
                        auto candidate = std::make_unique<torch::jit::mobile::Module>(torch::jit::_load_for_mobile(path.UTF8String));
                        ValidateOutput(candidate->forward({at::zeros({1, 3, 256, 256}, at::kFloat)}).toTensor());
                        self->_module = std::move(candidate);
                        self->_loadedHash = [hash copy];
                    }
                    dispatch_async(dispatch_get_main_queue(), ^{ result(nil); });
                } else {
                    if (!self->_module) throw std::runtime_error("Model is not initialized");
                    FlutterStandardTypedData *input = call.arguments[@"data"];
                    if (![input isKindOfClass:FlutterStandardTypedData.class] || input.data.length != 3 * 256 * 256 * sizeof(float)) throw std::runtime_error("Expected CHW float32 input");
                    const float *values = (const float *)input.data.bytes;
                    for (int i = 0; i < 3 * 256 * 256; i++) if (!std::isfinite(values[i])) throw std::runtime_error("Non-finite input");
                    auto tensor = at::from_blob((void *)values, {1, 3, 256, 256}, at::kFloat);
                    auto output = self->_module->forward({tensor}).toTensor().contiguous();
                    ValidateOutput(output);
                    NSData *logits = [NSData dataWithBytes:output.data_ptr<float>() length:256 * 256 * sizeof(float)];
                    NSDictionary *response = @{@"shape": @[@1, @1, @256, @256], @"logits": [FlutterStandardTypedData typedDataWithFloat32:logits]};
                    dispatch_async(dispatch_get_main_queue(), ^{ result(response); });
                }
            } catch (const std::exception &error) {
                NSString *message = [NSString stringWithUTF8String:error.what()];
                dispatch_async(dispatch_get_main_queue(), ^{ result([FlutterError errorWithCode:@"segmentation_native" message:message details:nil]); });
            }
        }
    });
}
@end
