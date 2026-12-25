import type { Difficulty, ExerciseType } from "@/lib/api/types";

/** Editor labels and needs of each contract exercise type (master plan §4.4). */
export const EXERCISE_TYPES: Record<
  ExerciseType,
  {
    label: string;
    description: string;
    usesChoices: boolean;
    needsAudio: boolean;
    needsPicture: boolean;
  }
> = {
  pictureRecognition: {
    label: "Picture recognition",
    description: "See a picture, choose the word.",
    usesChoices: true,
    needsAudio: false,
    needsPicture: true,
  },
  listenAndIdentify: {
    label: "Listen and identify",
    description: "Hear the pronunciation, choose the picture or word.",
    usesChoices: true,
    needsAudio: true,
    needsPicture: false,
  },
  wordRecognition: {
    label: "Word recognition",
    description: "See the written form, choose the meaning.",
    usesChoices: true,
    needsAudio: false,
    needsPicture: false,
  },
  audioMatching: {
    label: "Audio matching",
    description: "Match recordings to pictures or words.",
    usesChoices: false,
    needsAudio: true,
    needsPicture: false,
  },
  memoryMatching: {
    label: "Memory matching",
    description: "Flip cards to find matching pairs.",
    usesChoices: false,
    needsAudio: false,
    needsPicture: false,
  },
  dragDropMatching: {
    label: "Drag-and-drop matching",
    description: "Drag each word to its picture.",
    usesChoices: false,
    needsAudio: false,
    needsPicture: true,
  },
  wordDiscovery: {
    label: "Word discovery",
    description: "Meet each word with picture and audio.",
    usesChoices: false,
    needsAudio: true,
    needsPicture: false,
  },
  quickChallenge: {
    label: "Quick challenge",
    description: "Timed multiple choice.",
    usesChoices: true,
    needsAudio: false,
    needsPicture: false,
  },
  reviewChallenge: {
    label: "Review challenge",
    description: "Mixed review of words already learned.",
    usesChoices: true,
    needsAudio: false,
    needsPicture: false,
  },
};

export const EXERCISE_TYPE_KEYS = Object.keys(EXERCISE_TYPES) as ExerciseType[];

export const DIFFICULTY_LABELS: Record<Difficulty, string> = {
  beginner: "Beginner",
  intermediate: "Intermediate",
  advanced: "Advanced",
};
