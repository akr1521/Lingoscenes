import React from 'react';
import { fireEvent, render, screen } from '@testing-library/react-native';
import { ExerciseListening } from '@/components/ExerciseListening';
import { useAudioPlayer } from '@/hooks/useAudioPlayer';
import type { Exercise } from '@/types/database';

jest.mock('expo-haptics', () => ({
  impactAsync: jest.fn(() => Promise.resolve()),
  ImpactFeedbackStyle: { Light: 'light', Medium: 'medium', Heavy: 'heavy' },
}));

jest.mock('react-native-reanimated', () => require('react-native-reanimated/mock'));

jest.mock('@/hooks/useAudioPlayer', () => ({
  useAudioPlayer: jest.fn(),
}));

const useAudioPlayerMock = useAudioPlayer as jest.Mock;

const baseExercise: Exercise = {
  id: 'ex-l-1',
  story_id: 'story-1',
  scene_id: null,
  type: 'listening',
  question: 'What did you hear?',
  answer: 'Guten Morgen',
  options: ['Gute Nacht', 'Guten Morgen', 'Guten Tag'],
  explanation: null,
  order_index: 0,
  audio_url: 'https://example.com/clip.mp3',
};

function makePlayer(overrides: Partial<Record<string, unknown>> = {}) {
  return {
    state: 'idle',
    isPlaying: false,
    play: jest.fn(),
    pause: jest.fn(),
    replay: jest.fn(),
    ...overrides,
  };
}

function renderExercise(overrides: Partial<Exercise> = {}) {
  const onAnswered = jest.fn();
  const exercise = { ...baseExercise, ...overrides };
  render(<ExerciseListening exercise={exercise} onAnswered={onAnswered} />);
  return { onAnswered, exercise };
}

describe('ExerciseListening', () => {
  let player: ReturnType<typeof makePlayer>;

  beforeEach(() => {
    jest.clearAllMocks();
    player = makePlayer();
    useAudioPlayerMock.mockReturnValue(player);
  });

  it('loads the exercise audio with a per-exercise player id', () => {
    const { exercise } = renderExercise();

    expect(useAudioPlayerMock).toHaveBeenCalledWith(exercise.audio_url, { id: `exercise-${exercise.id}` });
  });

  it('shows Play audio and Replay when idle', () => {
    renderExercise();

    expect(screen.getByRole('button', { name: '▶ Play audio' })).toBeTruthy();
    expect(screen.getByRole('button', { name: '↺ Replay' })).toBeTruthy();
    expect(screen.queryByRole('button', { name: '⏸ Pause' })).toBeNull();
  });

  it('calls play when Play audio is pressed while idle', () => {
    renderExercise();

    fireEvent.press(screen.getByRole('button', { name: '▶ Play audio' }));

    expect(player.play).toHaveBeenCalledTimes(1);
    expect(player.pause).not.toHaveBeenCalled();
  });

  it('switches to Pause while playing and calls pause when pressed', () => {
    player = makePlayer({ state: 'playing', isPlaying: true });
    useAudioPlayerMock.mockReturnValue(player);
    renderExercise();

    expect(screen.queryByRole('button', { name: '▶ Play audio' })).toBeNull();
    fireEvent.press(screen.getByRole('button', { name: '⏸ Pause' }));

    expect(player.pause).toHaveBeenCalledTimes(1);
    expect(player.play).not.toHaveBeenCalled();
  });

  it('calls replay when Replay is pressed', () => {
    renderExercise();

    fireEvent.press(screen.getByRole('button', { name: '↺ Replay' }));

    expect(player.replay).toHaveBeenCalledTimes(1);
  });

  it('shows an error message when the audio fails to load', () => {
    useAudioPlayerMock.mockReturnValue(makePlayer({ state: 'error' }));
    renderExercise();

    expect(screen.getByText("Couldn't load audio for this exercise.")).toBeTruthy();
  });

  it('does not show an error message in normal states', () => {
    renderExercise();

    expect(screen.queryByText("Couldn't load audio for this exercise.")).toBeNull();
  });

  it('renders the multiple-choice options and forwards the answer to onAnswered', () => {
    const { onAnswered } = renderExercise();

    expect(screen.getByText('What did you hear?')).toBeTruthy();
    fireEvent.press(screen.getByRole('button', { name: 'Guten Morgen' }));

    expect(onAnswered).toHaveBeenCalledWith('Guten Morgen', true);
  });

  it('forwards a wrong answer as incorrect', () => {
    const { onAnswered } = renderExercise();

    fireEvent.press(screen.getByRole('button', { name: 'Gute Nacht' }));

    expect(onAnswered).toHaveBeenCalledWith('Gute Nacht', false);
  });
});
