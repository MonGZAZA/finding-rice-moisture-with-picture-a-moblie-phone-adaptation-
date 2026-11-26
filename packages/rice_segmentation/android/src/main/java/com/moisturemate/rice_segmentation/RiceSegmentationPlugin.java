package com.moisturemate.rice_segmentation;

import android.content.Context;
import android.os.Handler;
import android.os.Looper;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.security.MessageDigest;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import org.pytorch.IValue;
import org.pytorch.LiteModuleLoader;
import org.pytorch.Module;
import org.pytorch.Tensor;

/** Loads the .ptl with the Lite interpreter, never on Android's UI thread. */
public final class RiceSegmentationPlugin implements FlutterPlugin, MethodChannel.MethodCallHandler {
    private static final long[] INPUT = {1, 3, 256, 256};
    private final ExecutorService worker = Executors.newSingleThreadExecutor();
    private final Handler main = new Handler(Looper.getMainLooper());
    private MethodChannel channel;
    private Context context;
    private FlutterAssets assets;
    private Module module;
    private String loadedHash;

    @Override public void onAttachedToEngine(FlutterPluginBinding binding) {
        context = binding.getApplicationContext();
        assets = binding.getFlutterAssets();
        channel = new MethodChannel(binding.getBinaryMessenger(), "moisturemate/rice_segmentation");
        channel.setMethodCallHandler(this);
    }

    @Override public void onMethodCall(MethodCall call, MethodChannel.Result result) {
        if (!call.method.equals("initialize") && !call.method.equals("predict")) {
            result.notImplemented();
            return;
        }
        worker.execute(() -> {
            try {
                if (call.method.equals("initialize")) {
                    String asset = call.argument("asset");
                    String hash = call.argument("sha256");
                    Number bytes = call.argument("bytes");
                    if (asset == null || hash == null || !hash.matches("[0-9a-f]{64}") || bytes == null) {
                        throw new IllegalArgumentException("Invalid model identity");
                    }
                    if (module == null || !hash.equals(loadedHash)) {
                        File model = modelFile(asset, hash, bytes.longValue());
                        Module candidate = LiteModuleLoader.load(model.getAbsolutePath());
                        try {
                            validate(candidate.forward(IValue.from(Tensor.fromBlob(new float[3 * 256 * 256], INPUT))).toTensor());
                        } catch (Exception | LinkageError error) {
                            candidate.destroy();
                            throw error;
                        }
                        if (module != null) module.destroy();
                        module = candidate;
                        loadedHash = hash;
                    }
                    main.post(() -> result.success(null));
                } else {
                    if (module == null) throw new IllegalStateException("Model is not initialized");
                    float[] data = call.argument("data");
                    if (data == null || data.length != 3 * 256 * 256) {
                        throw new IllegalArgumentException("Expected 196608 CHW float32 values");
                    }
                    for (float value : data) {
                        if (Float.isNaN(value) || Float.isInfinite(value)) throw new IllegalArgumentException("Non-finite input");
                    }
                    Tensor output = module.forward(IValue.from(Tensor.fromBlob(data, INPUT))).toTensor();
                    validate(output);
                    Map<String, Object> response = new HashMap<>();
                    ArrayList<Long> shape = new ArrayList<>();
                    for (long dimension : output.shape()) shape.add(dimension);
                    response.put("shape", shape);
                    response.put("logits", output.getDataAsFloatArray());
                    main.post(() -> result.success(response));
                }
            } catch (Exception | LinkageError error) {
                main.post(() -> result.error("segmentation_" + call.method, error.toString(), null));
            }
        });
    }

    private static void validate(Tensor output) {
        long[] shape = output.shape();
        if (shape.length != 4 || shape[0] != 1 || shape[1] != 1 || shape[2] != 256 || shape[3] != 256) {
            throw new IllegalStateException("Expected [1,1,256,256] model output");
        }
        for (float value : output.getDataAsFloatArray()) {
            if (Float.isNaN(value) || Float.isInfinite(value)) throw new IllegalStateException("Non-finite model output");
        }
    }

    private File modelFile(String asset, String hash, long bytes) throws Exception {
        File directory = new File(context.getCacheDir(), "rice_segmentation");
        if (!directory.isDirectory() && !directory.mkdirs()) throw new IllegalStateException("Cannot create model cache");
        File file = new File(directory, hash + ".ptl");
        if (file.isFile() && file.length() == bytes && digest(file).equals(hash)) return file;
        File temporary = new File(directory, hash + ".tmp");
        try (InputStream input = context.getAssets().open(assets.getAssetFilePathByName(asset));
             FileOutputStream output = new FileOutputStream(temporary)) {
            byte[] buffer = new byte[65536];
            int count;
            while ((count = input.read(buffer)) != -1) output.write(buffer, 0, count);
        }
        if (temporary.length() != bytes || !digest(temporary).equals(hash)) {
            temporary.delete();
            throw new IllegalStateException("Model asset checksum mismatch; retrieve Git LFS weights before building");
        }
        if (file.exists() && !file.delete()) throw new IllegalStateException("Cannot replace model cache");
        if (!temporary.renameTo(file)) throw new IllegalStateException("Cannot finalize model cache");
        return file;
    }

    private static String digest(File file) throws Exception {
        MessageDigest digest = MessageDigest.getInstance("SHA-256");
        try (InputStream input = new FileInputStream(file)) {
            byte[] buffer = new byte[65536];
            int count;
            while ((count = input.read(buffer)) != -1) digest.update(buffer, 0, count);
        }
        StringBuilder hex = new StringBuilder();
        for (byte value : digest.digest()) hex.append(String.format("%02x", value & 255));
        return hex.toString();
    }

    @Override public void onDetachedFromEngine(FlutterPluginBinding binding) {
        channel.setMethodCallHandler(null);
        worker.execute(() -> { if (module != null) module.destroy(); });
        worker.shutdown();
    }
}
