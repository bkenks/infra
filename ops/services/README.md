# Services

Manual steps for stacks that can't be fully automated from the model. Stack
definitions live in `model/services/`; `out/` is regenerated (and wiped) on
every `mise run cue:render`, so don't put docs there.

## Post-deploy setup

### NetBox

Runs on `littlebuddy` and is served at <https://netbox.ktbcloud.com>.

The stack sets `SKIP_SUPERUSER=true`, so no admin account exists after the
first deploy. After `netbox-app` reports healthy, create one on `bill`:

```shell
docker exec -it netbox-app /opt/netbox/netbox/manage.py createsuperuser
```

The command asks for a username, an email address and a password. Save the
password in the `netbox` item in the `infra` 1Password vault.

### Frigate

Runs on `paiki`. The UI is at <https://frigate.ktbinternal.com>, a private Pangolin
resource, so the Pangolin client must be connected. On the LAN it is also at
<http://paiki:8971>. Recordings go to the NAS.

Before the first deploy:

1. In DSM, create the shared folder `frigate` and give it the same NFS rule
   as `streaming`. Then run `10_system.yml` against `paiki`, which mounts the
   share at `/mnt/frigate`.
2. Add a `frigate` item with an `RTSP_PASSWORD` field to the `infra`
   1Password vault. The stack won't start without it.
3. Seed `/srv/docker/bind-mounts/apps/frigate/config/config.yml`. After
   that, Frigate manages the file from its UI, so it isn't kept in git.

```yaml
mqtt:
  enabled: false

tls:
  enabled: false # Pangolin terminates TLS; its upstream is plain http

detectors:
  ov:
    type: openvino
    device: GPU # N150 iGPU, shared with Plex

model: # bundled SSDLite; switch to YOLOv9-t 320 later for accuracy
  width: 300
  height: 300
  input_tensor: nhwc
  input_pixel_format: bgr
  path: /openvino-model/ssdlite_mobilenet_v2.xml
  labelmap_path: /openvino-model/coco_91cl_bkgr.txt

ffmpeg:
  hwaccel_args: preset-vaapi # N150 is gen12 graphics

record:
  enabled: true
  continuous:
    days: 7
  motion:
    days: 14
  alerts:
    retain:
      days: 30
  detections:
    retain:
      days: 30

snapshots:
  enabled: true
  retain:
    default: 30

go2rtc:
  streams:
    front: # one entry per camera
      - rtsp://admin:{FRIGATE_RTSP_PASSWORD}@CAMERA_IP:554/main

cameras:
  front:
    ffmpeg:
      inputs:
        - path: rtsp://127.0.0.1:8554/front # restream: one connection to the camera
          input_args: preset-rtsp-restream
          roles: [record]
        - path: rtsp://admin:{FRIGATE_RTSP_PASSWORD}@CAMERA_IP:554/sub
          roles: [detect]
    detect:
      width: 1280
      height: 720
      fps: 5
```

On first start, Frigate prints the `admin` password in its logs:
`docker logs frigate-app 2>&1 | grep -i password`.
