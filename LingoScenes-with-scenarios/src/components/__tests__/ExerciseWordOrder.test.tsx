import React from 'react';
import { fireEvent, render, screen } from '@testing-library/react-native';
import { ExerciseWordOrder } from '@/components/ExerciseWordOrder';
import type { Exercise } from '@/types/database';

jest.mock('expo-haptics', () => ({
  impactAsync: jest.fn(() => Promise.resolve()),
  ImpactFeedbackStyle: { Light: 'light', Medium: 'medium', Heavy: 'heavy' },
}));

// Unique words so each chip lives in exactly one place (bank or answer zone) at a time.
const baseExercise: Exercise = {
  id: 'ex-wo-1',
  story_id: 'story-1',
  scene_id: null,
  type: 'word_order',
  question: 'Put the words in order',
  answer: 'Ich trinke Kaffee',
  options: ['Kaffee', 'Ich', 'trinke'],
  explanation: null,
  order_index: 0,
  audio_url: null,
};

function renderExercise(overrides: Partial<Exercise> = {}) {
  const onAnswered = jest.fn();
  const exercise = { ...baseExercise, ...overrides };
  render(<ExerciseWordOrder exercise={exercise} onAnswered={onAnswered} />);
  return { onAnswered };
}

const checkButton = () => screen.getByRole('button', { name: 'Check' });

describe('ExerciseWordOrder', () => {
  beforeEach(() => {
    jest.clearAllMocks();
  });

  it('renders the question and the empty-state placeholder', () => {
    renderExercise();

    expect(screen.getByText('Put the words in order')).toBeTruthy();
    expect(screen.getByText('Tap words below to build the sentence')).toBeTruthy();
  });

  it('renders every option as a tappable word in the bank', () => {
    renderExercise();

    expect(screen.getByText('Kaffee')).toBeTruthy();
    expect(screen.getByText('Ich')).toBeTruthy();
    expect(screen.getByText('trinke')).toBeTruthy();
  });

  it('falls back to splitting the answer on spaces when options are null', () => {
    renderExercise({ options: null });

    expect(screen.getByText('Ich')).toBeTruthy();
    expect(screen.getByText('trinke')).toBeTruthy();
    expect(screen.getByText('Kaffee')).toBeTruthy();
  });

  it('moves a tapped word from the bank into the answer zone', () => {
    renderExercise();

    fireEvent.press(screen.getByText('Ich'));

    expect(screen.queryByText('Tap words below to build the sentence')).toBeNull();
    expect(screen.getByText('Ich')).toBeTruthy(); // still shown once, now as a chosen chip
  });

  it('returns a chosen word to the bank when tapped again', () => {
    renderExercise();

    fireEvent.press(screen.getByText('Ich'));
    fireEvent.press(screen.getByText('Ich'));

    expect(screen.getByText('Tap words below to build the sentence')).toBeTruthy();
  });

  it('keeps Check disabled until every word has been placed', () => {
    const { onAnswered } = renderExercise();

    fireEvent.press(screen.getByText('Ich'));
    fireEvent.press(checkButton());

    expect(onAnswered).not.toHaveBeenCalled();
  });

  it('reports a correctly ordered sentence as correct', () => {
    const { onAnswered } = renderExercise();

    fireEvent.press(screen.getByText('Ich'));
    fireEvent.press(screen.getByText('trinke'));
    fireEvent.press(screen.getByText('Kaffee'));
    fireEvent.press(checkButton());

    expect(onAnswered).toHaveBeenCalledWith('Ich trinke Kaffee', true);
    expect(screen.queryByText(/Correct answer:/)).toBeNull();
  });

  it('reports a wrongly ordered sentence as incorrect and shows the correction', () => {
    const { onAnswered } = renderExercise();

    fireEvent.press(screen.getByText('Kaffee'));
    fireEvent.press(screen.getByText('trinke'));
    fireEvent.press(screen.getByText('Ich'));
    fireEvent.press(checkButton());

    expect(onAnswered).toHaveBeenCalledWith('Kaffee trinke Ich', false);
    expect(screen.getByText('Correct answer: Ich trinke Kaffee')).toBeTruthy();
  });

  it('ignores letter case and surrounding whitespace when grading', () => {
    const { onAnswered } = renderExercise({ answer: '  Ich trinke Kaffee ' });

    fireEvent.press(screen.getByText('Ich'));
    fireEvent.press(screen.getByText('trinke'));
    fireEvent.press(screen.getByText('Kaffee'));
    fireEvent.press(checkButton());

    expect(onAnswered).toHaveBeenCalledWith('Ich trinke Kaffee', true);
  });

  it('locks the word bank and hides Check once the answer is revealed', () => {
    const { onAnswered } = renderExercise();

    fireEvent.press(screen.getByText('Ich'));
    fireEvent.press(screen.getByText('trinke'));
    fireEvent.press(screen.getByText('Kaffee'));
    fireEvent.press(checkButton());

    // Tapping a chosen chip after reveal must not return it to the bank.
    fireEvent.press(screen.getByText('Ich'));
    expect(screen.queryByText('Tap words below to build the sentence')).toBeNull();
    expect(screen.queryByRole('button', { name: 'Check' })).toBeNull();
    expect(onAnswered).toHaveBeenCalledTimes(1);
  });
});
