"""Feed the player's channel logo crop into the unmodified AdHush detector."""

import numpy as np

from adhush.config import FusionConfig, LogoAbsenceConfig, RoiConfig
from adhush.detect.fusion import Fusion
from adhush.detect.logo_absence import LogoAbsenceDetector
from adhush.events import FrameEvent
from adhush.state import Action, AdState, AdStateMachine


logo_config = LogoAbsenceConfig(
    roi=RoiConfig(x=0.0, y=0.0, w=1.0, h=1.0),
    absence_frames=34,
    require_sighting=True,
    template="logo.npz",
    present_threshold=profile_threshold,
)
fusion_config = FusionConfig()
logo = LogoAbsenceDetector(logo_config)
fusion = Fusion(fusion_config, {logo.name: 0.45}, (logo.name,))
machine = AdStateMachine(fusion_config)


def reset():
    global machine
    logo.warmup()
    fusion.reset()
    machine = AdStateMachine(fusion_config)


def detect(pixels, seconds):
    # Canvas delivers RGBA, while AdHush expects BGR or luma.
    rgba = np.asarray(pixels.to_py()).reshape(profile_height, profile_width, 4)
    logo.observe_frame(FrameEvent(seconds, rgba[:, :, 2::-1]))
    vote = logo.vote(seconds)
    action = machine.update(fusion.combine([vote] if logo.voting else [], seconds))
    if action is Action.UNMUTE and not logo.program_present:
        # A forced recovery cannot re-mute until the logo is observed again.
        logo.warmup()
        fusion.reset()
    return machine.state is AdState.AD
