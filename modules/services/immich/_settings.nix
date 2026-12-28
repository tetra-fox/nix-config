# immich's own settings, the ones its admin ui would otherwise keep in the db
{
  fqdn,
  oidcSlug,
  oidcSecret,
}: {
  config,
  topo,
  ...
}: let
  cfg = config.lab.immich;
in {
  services.immich.settings = {
    backup.database = {
      # UTC, before the store box's 14:30 restic run. see SCHEDULE.md
      cronExpression = "0 14 * * *";
      enabled = true;
      keepLastAmount = 14;
    };

    ffmpeg = {
      accel = "disabled";
      accelDecode = true;
      acceptedAudioCodecs = ["aac" "mp3" "opus"];
      acceptedContainers = ["mov" "mp4" "ogg" "webm"];
      acceptedVideoCodecs = ["h264" "hevc"];
      bframes = -1;
      cqMode = "auto";
      crf = 28;
      gopSize = 0;
      maxBitrate = "0"; # immich wants this as a string
      preferredHwDevice = "auto";
      preset = "faster";
      realtime = {
        enabled = true;
        resolutions = [480 720 1080 1440 2160];
        videoCodecs = ["h264" "hevc" "av1"];
      };
      refs = 0;
      targetAudioCodec = "aac";
      targetResolution = "original";
      targetVideoCodec = "hevc";
      temporalAQ = false;
      threads = 0;
      tonemap = "mobius";
      transcode = "required";
      twoPass = false;
    };

    image = {
      colorspace = "p3";
      extractEmbedded = false;
      fullsize = {
        enabled = false;
        format = "jpeg";
        progressive = false;
        quality = 80;
      };
      preview = {
        format = "jpeg";
        progressive = false;
        quality = 80;
        size = 1440;
      };
      thumbnail = {
        format = "webp";
        progressive = false;
        quality = 80;
        size = 250;
      };
    };

    # UTC, see SCHEDULE.md
    integrityChecks = {
      checksumFiles = {
        cronExpression = "0 13 * * *";
        enabled = true;
        # a fraction, not a percent. 5% a day rechecks the library every 20 days. at 1 only the
        # time limit binds, and an hour reads about 400G off the nas
        percentageLimit = 0.05;
        timeLimit = 3600000;
      };
      missingFiles = {
        cronExpression = "0 13 * * *";
        enabled = true;
      };
      untrackedFiles = {
        cronExpression = "0 13 * * *";
        enabled = true;
      };
    };

    job = {
      backgroundTask.concurrency = 5;
      editor.concurrency = 2;
      faceDetection.concurrency = 2;
      integrityCheck.concurrency = 1;
      library.concurrency = 5;
      metadataExtraction.concurrency = 5;
      migration.concurrency = 5;
      notifications.concurrency = 5;
      ocr.concurrency = 1;
      search.concurrency = 5;
      sidecar.concurrency = 5;
      smartSearch.concurrency = 2;
      thumbnailGeneration.concurrency = 5;
      videoConversion.concurrency = 1;
      workflow.concurrency = 5;
    };

    library = {
      scan = {
        # UTC, see SCHEDULE.md
        cronExpression = "0 12 * * *";
        enabled = true;
      };
      watch.enabled = false;
    };

    logging = {
      enabled = true;
      level = "log";
    };

    machineLearning = {
      availabilityChecks = {
        enabled = true;
        interval = 30000;
        timeout = 2000;
      };
      clip = {
        enabled = true;
        modelName = "ViT-SO400M-16-SigLIP2-384__webli";
      };
      duplicateDetection = {
        enabled = true;
        maxDistance = 0.01;
      };
      enabled = true;
      facialRecognition = {
        enabled = true;
        maxDistance = 0.5;
        minFaces = 3;
        minScore = 0.7;
        modelName = "buffalo_l";
      };
      ocr = {
        enabled = true;
        maxResolution = 736;
        minDetectionScore = 0.5;
        minRecognitionScore = 0.8;
        modelName = "PP-OCRv5_mobile";
      };
      urls = ["http://localhost:3003"];
    };

    map = {
      darkStyle = "https://tiles.immich.cloud/v1/style/dark.json";
      enabled = true;
      lightStyle = "https://tiles.immich.cloud/v1/style/light.json";
    };

    metadata.faces.import = false;

    newVersionCheck = {
      channel = "stable";
      enabled = true;
    };

    nightlyTasks = {
      clusterNewFaces = true;
      databaseCleanup = true;
      generateMemories = true;
      missingThumbnails = true;
      startTime = "12:00"; # UTC, see SCHEDULE.md
      syncQuotaUsage = true;
    };

    notifications.smtp = {
      enabled = false;
      from = "";
      replyTo = "";
      transport = {
        host = "";
        ignoreCert = false;
        password = "";
        port = 587;
        secure = false;
        username = "";
      };
    };

    oauth = {
      allowInsecureRequests = false;
      autoLaunch = false;
      autoRegister = true;
      buttonText = "Login with Authentik";
      # "" when oauth is off, matching immich's settings export
      clientId =
        if cfg.oauth.clientId != null
        then cfg.oauth.clientId
        else "";
      clientSecret =
        if cfg.oauth.clientId != null
        then {_secret = config.sops.secrets.${oidcSecret}.path;}
        else "";
      defaultStorageQuota = null;
      enabled = cfg.oauth.clientId != null;
      endSessionEndpoint = "";
      issuerUrl =
        if cfg.oauth.clientId != null
        then "${(topo.provider "auth-server").url}/application/o/${oidcSlug}/"
        else "";
      mobileOverrideEnabled = false;
      mobileRedirectUri = "";
      profileSigningAlgorithm = "none";
      prompt = "";
      # authentik's application entitlements (admin, user) arrive as `roles`
      roleClaim = "roles";
      scope = "openid email profile entitlements";
      signingAlgorithm = "RS256";
      storageLabelClaim = "preferred_username";
      storageQuotaClaim = "immich_quota";
      timeout = 30000;
      tokenEndpointAuthMethod = "client_secret_post";
    };

    passwordLogin.enabled = true;

    reverseGeocoding.enabled = true;

    server = {
      externalDomain = "https://${fqdn}";
      loginPageMessage = "";
      publicUsers = true;
    };

    storageTemplate = {
      enabled = false;
      hashVerificationEnabled = true;
      template = "{{y}}/{{y}}-{{MM}}-{{dd}}/{{filename}}";
    };

    templates.email = {
      albumInviteTemplate = "";
      albumUpdateTemplate = "";
      welcomeTemplate = "";
    };

    theme.customCss = "";

    trash = {
      days = 30;
      enabled = true;
    };

    user.deleteDelay = 7;
  };
}
