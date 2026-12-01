import com.android.tools.preview.multipreview.BaseAnnotationRepresentation;
import com.android.tools.preview.multipreview.PreviewMethod;
import com.android.tools.preview.multipreview.PreviewMethodFinder;
import com.google.gson.Gson;
import com.google.gson.JsonArray;
import com.google.gson.JsonElement;
import com.google.gson.JsonObject;
import com.google.gson.JsonParser;
import java.io.File;
import java.io.Reader;
import java.io.Writer;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;

public final class PreviewFinder {
    private PreviewFinder() {}

    public static void main(String[] args) throws Exception {
        if (args.length != 2) {
            System.err.println("usage: PreviewFinder <request.json> <output.json>");
            System.exit(2);
        }

        JsonObject request;
        try (Reader reader = Files.newBufferedReader(Path.of(args[0]), StandardCharsets.UTF_8)) {
            request = JsonParser.parseReader(reader).getAsJsonObject();
        }

        PreviewMethodFinder finder = new PreviewMethodFinder(
            files(request, "classDirectories"), List.of(), List.of(), List.of(), files(request, "jars"));

        JsonArray methods = new JsonArray();
        for (PreviewMethod method : finder.findAllPreviewMethods()) {
            JsonArray previews = new JsonArray();
            for (BaseAnnotationRepresentation annotation : method.getPreviewAnnotations()) {
                JsonObject params = new JsonObject();
                for (Map.Entry<String, Object> parameter : annotation.getParameters().entrySet()) {
                    params.addProperty(parameter.getKey(), String.valueOf(parameter.getValue()));
                }
                previews.add(params);
            }

            JsonObject entry = new JsonObject();
            entry.addProperty("methodFqn", method.getMethod().getMethodFqn());
            entry.add("previews", previews);
            methods.add(entry);
        }

        try (Writer writer = Files.newBufferedWriter(Path.of(args[1]), StandardCharsets.UTF_8)) {
            new Gson().toJson(methods, writer);
        }
    }

    private static List<File> files(JsonObject request, String key) {
        List<File> files = new ArrayList<>();
        if (request.has(key)) {
            for (JsonElement path : request.getAsJsonArray(key)) {
                files.add(new File(path.getAsString()));
            }
        }
        return files;
    }
}
